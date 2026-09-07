#!/usr/bin/env bash
# tests/test_entrypoint_claude_install.sh — the entrypoint's Claude Code native
# install block (ADR-0039, as amended by session-execution-identity.md §SH).
#
# The entrypoint as a whole is image plumbing (socket GID, proxy, gosu, tmux) and
# is only verifiable after `cco build && cco start` on a real container. The
# install BLOCK, however, is self-contained enough to run in a sandbox: these
# tests extract it verbatim from config/entrypoint.sh, re-root its hardcoded
# /home/claude paths into a tmpdir, and drive it against a fake install.sh that
# reproduces the real one's contract — `claude install` REFUSES to overwrite a
# launcher it did not create, and exits non-zero.
#
# What that contract costs us in production: the launcher lives in the CACHE
# install dir, which is shared by every project and every session. One foreign
# launcher (an npm-era wrapper, a `claude migrate-installer` result, a symlink
# dangling into a wiped share/claude/versions) made EVERY `cco start` FATAL until
# `cco build --no-cache`. The block must therefore clear the launcher path before
# installing — and must still not reinstall when the install is present and the
# request is unchanged ("one-time per cache").
#
# ── The §SH contract these tests measure ──────────────────────────────
#
# Because that install dir is SHARED, "clear the launcher path" was itself two
# defects (ADR-0039 Amendment A1). What must hold:
#
#   SH-1  A `mkdir` mutex at bin/.cco-install.lock wraps the whole block, and the
#         install condition is RE-EVALUATED inside it: a session that arrives
#         mid-install waits, then finds the launcher present and installs
#         nothing. A live lock is waited on for up to 180 s, a lock older than
#         300 s is reclaimed on arrival, and a lock STILL held when the wait
#         budget expires is reclaimed once — the waiter then holds a lock of its
#         own rather than installing beside a corpse it leaves in place (U1-D2).
#         The launcher is RENAMED ASIDE to
#         bin/.claude.cco-prev, never `rm -rf`d, so a failed install restores
#         exactly what it displaced instead of leaving every project on the
#         machine with no launcher at all.
#   SH-2  The marker is a SET — bin/.cco-claude-req/<sanitised-request>, one file
#         per request — not the single-valued bin/.cco-claude-channel. Install
#         iff the launcher is ABSENT or NO marker exists for this request, so
#         request A → B → A performs TWO installs and then stops — one per
#         distinct request — instead of reinstalling on every alternation
#         forever. The count is asserted below, in
#         test_entrypoint_install_marker_is_a_set_of_requests.
#
# ⚠ U1-D1 ruled that the old single-valued `.cco-claude-channel` gets NO legacy
# handling (the file lives in the host CACHE dir, outside all four migration
# scopes). Every assertion on that filename is therefore rewritten here, not
# double-branched: on first contact a machine reinstalls once and self-heals.
#
# 📝 NOT MEASURED HERE: the reclaim's "once only" guard. A SECOND expiry needs a
# live peer that re-takes the lock in the window between our `rm -rf` and our
# `mkdir` — microseconds wide, and not forceable from a test without a seam
# inside the loop. What IS measured is both exits of the first expiry: reclaim
# and hold, and the degraded fall-through when the reclaim cannot take it.
#
# 📝 SH-1b — the host verification — is NOT in this file and cannot be: it needs
# two real terminals racing a re-pin and sampling `bin/claude` for an ENOENT
# window that only a real bind mount has. It is roadmap entry **U1.12**, still
# owed. What IS measured here is its in-sandbox consequence (the second session
# performs no second install), which catches a missing re-check but not a
# transient absence.

# ── Harness ───────────────────────────────────────────────────────────

# Extract the install block from the real entrypoint, re-rooted into $1 (the
# sandbox home) and prefixed with the entrypoint's own _log. Echoes the path to
# the runnable script. Extraction is anchored on the block's first statement
# (CLAUDE_BIN=) and the header of the next block, so the test tracks the source.
#
# _log is reproduced WITH its real CCO_DEBUG gate, not as a bare echo: M10/M11
# are specified as always visible, and an ungated stand-in would let an
# implementation emit them through _log and still pass the visibility assertions.
_extract_claude_install_block() {
    local sandbox_home="$1" out="$2"
    {
        printf '#!/bin/bash\nset -e\n'
        printf '_log() { if [ "${CCO_DEBUG:-}" = "1" ]; then echo "[entrypoint] $*" >&2; fi; }\n'
        awk '/^CLAUDE_BIN=/{f=1} /^# ── Debug: log env vars/{f=0} f' \
            "$REPO_ROOT/config/entrypoint.sh" \
            | sed "s#/home/claude#${sandbox_home}#g"
    } > "$out"
    # A silent extraction miss would make every assertion below vacuous.
    grep -q 'install.sh' "$out" || fail "install block extraction missed install.sh"
    # ── The extraction-window guard ───────────────────────────────────
    # The awk window above runs from /^CLAUDE_BIN=/ to the next block's header.
    # ANYTHING THE IMPLEMENTATION PLACES OUTSIDE THAT WINDOW IS EXECUTED BY NO
    # TEST IN THIS FILE, AND THE SUITE STILL REPORTS GREEN — a mutex hoisted
    # above CLAUDE_BIN= would be an unrun guard behind six passing tests. That
    # silent-pass mode is the whole reason these two lines exist: they turn "the
    # guard was placed out of reach" into a loud failure at setup time. Keep the
    # lock and the marker set inside the window, or move the anchor and prove the
    # move discriminates (roadmap U1.7 constraint).
    grep -q '\.cco-install\.lock' "$out" \
        || fail "extraction window misses the install mutex (.cco-install.lock) — it is outside /^CLAUDE_BIN=/ … /^# ── Debug: log env vars/, so no test in this file executes it"
    grep -q '\.cco-claude-req' "$out" \
        || fail "extraction window misses the request marker set (.cco-claude-req) — it is outside /^CLAUDE_BIN=/ … /^# ── Debug: log env vars/, so no test in this file executes it"
    chmod +x "$out"
}

# Stubs for what the block shells out to. gosu drops its user arg and runs the
# command; chown/curl are faked (the sandbox is already ours; the network is not
# available and would not be deterministic anyway).
#
# The fake install.sh mirrors the real installer's observable behavior: it drops
# the version under share/claude/versions/<v> and symlinks bin/claude at it —
# unless something that is not one of its own launchers already sits there, in
# which case it refuses with the real error text. Every invocation is appended to
# $INSTALL_LOG so "did we (re)install?" is assertable.
#
# Two optional hooks, both no-ops unless the test exports them, let a test observe
# the CRITICAL SECTION from inside it — the only place where the lock is provably
# held by the block itself rather than by a fixture the test guessed the shape of:
#   INSTALL_SLEEP=<s>     stay inside the lock for <s> seconds
#   LOCK_SNAPSHOT=<path>  copy the live lock directory to <path>
_setup_entrypoint_mocks() {
    local mock_bin="$1" sandbox_home="$2"
    mkdir -p "$mock_bin"

    cat > "$mock_bin/gosu" <<'GOSU'
#!/bin/bash
shift            # drop the user argument — the sandbox is already ours
exec "$@"
GOSU

    cat > "$mock_bin/chown" <<'CHOWN'
#!/bin/bash
exit 0
CHOWN

    # `curl -fsSL https://claude.ai/install.sh` → emit the fake installer on stdout,
    # exactly as the real pipeline expects (`curl … | bash -s "$CLAUDE_REQ"`).
    cat > "$mock_bin/curl" <<CURL
#!/bin/bash
cat "$mock_bin/fake-install.sh"
CURL

    cat > "$mock_bin/fake-install.sh" <<INSTALLER
#!/bin/bash
req="\${1:-latest}"
echo "\$req" >> "\$INSTALL_LOG"

versions="${sandbox_home}/.local/share/claude/versions"
launcher="${sandbox_home}/.local/bin/claude"
lock="${sandbox_home}/.local/bin/.cco-install.lock"

# Observe the block's own critical section (see the hooks above). The snapshot is
# taken here, and only here, because here the lock is provably held.
if [ -n "\${LOCK_SNAPSHOT:-}" ] && [ -d "\$lock" ]; then
    rm -rf "\$LOCK_SNAPSHOT"
    cp -R "\$lock" "\$LOCK_SNAPSHOT"
fi
if [ -n "\${INSTALL_SLEEP:-}" ]; then
    sleep "\$INSTALL_SLEEP"
fi

# Resolve the channel to a concrete version, as the real installer does.
ver="\$req"
[ "\$req" = "latest" ] && ver="2.1.210"
[ "\$req" = "stable" ] && ver="2.0.0"

mkdir -p "\$versions"
printf '#!/bin/bash\necho %s\n' "\$ver" > "\$versions/\$ver"
chmod +x "\$versions/\$ver"

# The refusal, modeled on the real installer's own error text: it overwrites the
# launcher only when that launcher is one it owns AND is working — i.e. a live
# symlink into versions/. Anything else (a foreign wrapper, a symlink dangling at
# a version that no longer exists) is left alone and the install fails.
if [ -e "\$launcher" ] || [ -L "\$launcher" ]; then
    target="\$(readlink "\$launcher" 2>/dev/null || true)"
    ours=""
    case "\$target" in
        "\$versions"/*) [ -e "\$target" ] && ours=1 ;;
    esac
    if [ -z "\$ours" ]; then
        echo "Failed to create executable at \$launcher. Source file exists: true." >&2
        echo "the existing file there was not created by the native installer and is not a working launcher" >&2
        exit 1
    fi
fi

ln -sfn "\$versions/\$ver" "\$launcher"
echo "Claude Code successfully installed!"
INSTALLER

    chmod +x "$mock_bin"/gosu "$mock_bin"/chown "$mock_bin"/curl "$mock_bin"/fake-install.sh
}

# Full sandbox: dirs the compose bind-mounts would provide, mocks, extracted
# block. Sets $SANDBOX_HOME, $BLOCK, $INSTALL_LOG plus the four paths the §SH
# contract names, for the test body.
_setup_install_sandbox() {
    local tmpdir="$1"
    SANDBOX_HOME="$tmpdir/home-claude"
    BLOCK="$tmpdir/install-block.sh"
    INSTALL_LOG="$tmpdir/install.log"
    export INSTALL_LOG
    : > "$INSTALL_LOG"
    mkdir -p "$SANDBOX_HOME/.local/bin" "$SANDBOX_HOME/.local/share/claude"
    LAUNCHER="$SANDBOX_HOME/.local/bin/claude"
    PREV_LAUNCHER="$SANDBOX_HOME/.local/bin/.claude.cco-prev"
    LOCK_DIR="$SANDBOX_HOME/.local/bin/.cco-install.lock"
    MARKER_DIR="$SANDBOX_HOME/.local/bin/.cco-claude-req"
    VERSIONS="$SANDBOX_HOME/.local/share/claude/versions"
    _setup_entrypoint_mocks "$tmpdir/mockbin" "$SANDBOX_HOME"
    _extract_claude_install_block "$SANDBOX_HOME" "$BLOCK"
    PATH="$tmpdir/mockbin:$PATH"
}

# ── Concurrency helpers ───────────────────────────────────────────────
# Two sessions racing the shared install dir is the situation §SH exists for, so
# it has to be run, not simulated. Everything here is bounded: a wait budget that
# never expires must fail this suite, never hang it.

# Start the extracted block in the background with the given VAR=VALUE
# assignments. Sets $BLOCK_PID and $BLOCK_OUT (a fresh file per call) — copy both
# into locals right away when a second session is about to be started.
_block_start_bg() {
    _BLOCK_BG_N=$(( ${_BLOCK_BG_N:-0} + 1 ))
    BLOCK_OUT="$(dirname "$BLOCK")/block-bg-${_BLOCK_BG_N}.out"
    : > "$BLOCK_OUT"
    env "$@" bash "$BLOCK" > "$BLOCK_OUT" 2>&1 &
    BLOCK_PID=$!
}

# Wait for a backgrounded block. Returns its exit status, or 124 if it is still
# running after <timeout> seconds (and kills it). 124 is itself a finding: the
# only way to exceed a few seconds here is to sit out a wait budget.
_wait_block() {
    local pid="$1" timeout="$2" deadline rc
    deadline=$(( $(date +%s) + timeout ))
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$(date +%s)" -ge "$deadline" ]; then
            kill -9 "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
            return 124
        fi
        sleep 0.2
    done
    wait "$pid"; rc=$?
    return $rc
}

# Poll until the block has taken the mutex (bounded). Returns 1 if it never does.
_wait_for_lock() {
    local timeout="$1" deadline
    deadline=$(( $(date +%s) + timeout ))
    while [ ! -d "$LOCK_DIR" ]; do
        [ "$(date +%s)" -ge "$deadline" ] && return 1
        sleep 0.2
    done
    return 0
}

# epoch → the [[CC]YY]MMDDhhmm[.SS] stamp `touch -t` wants. BSD date spells it
# -r, GNU date -d @…; -r on GNU means "reference file", which fails on a number
# and falls through.
_touch_stamp() {
    date -r "$1" +%Y%m%d%H%M.%S 2>/dev/null || date -d "@$1" +%Y%m%d%H%M.%S
}

# Age a captured lock by <secs> so the block must read it as stale.
#
# The design fixes that the lock body carries a timestamp; it does NOT fix the
# encoding. So both forms a shell implementation can read the age from are aged
# together: the directory's own mtime, and any epoch-seconds field in the body.
# If a lock ever records its age some third way this helper misses, the stale
# test below fails — and the fix is to teach this helper that encoding, never to
# weaken the assertion.
_age_lock() {
    local lock="$1" secs="$2" old stamp f
    old=$(( $(date +%s) - secs ))
    for f in "$lock"/* "$lock"/.[!.]*; do
        [ -f "$f" ] || continue
        sed -E "s/[0-9]{10}/$old/g" "$f" > "$f.aged" && mv "$f.aged" "$f"
    done
    stamp=$(_touch_stamp "$old")
    # Files first, then the directory: touching a child bumps the parent's mtime.
    find "$lock" ! -type d -exec touch -t "$stamp" {} \; 2>/dev/null || true
    touch -t "$stamp" "$lock" 2>/dev/null || true
}

# One string covering both shapes a launcher can take, so a single assert_equals
# answers "byte-identical": a symlink is its target, a regular file is its bytes.
_launcher_fingerprint() {
    local p="$1"
    if [ -L "$p" ]; then
        printf 'symlink:%s' "$(readlink "$p")"
    elif [ -f "$p" ]; then
        printf 'file:%s' "$(cksum < "$p")"
    elif [ -d "$p" ]; then
        printf 'directory'
    else
        printf 'absent'
    fi
}

# ── 1. The regression: a foreign launcher must not be fatal ───────────

test_entrypoint_install_replaces_foreign_launcher() {
    # An npm-era wrapper script at the launcher path — the state that made
    # `cco start` FATAL for every project sharing the CACHE dir.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    printf '#!/bin/sh\nexec node /usr/lib/node_modules/claude/cli.js "$@"\n' \
        > "$SANDBOX_HOME/.local/bin/claude"
    chmod +x "$SANDBOX_HOME/.local/bin/claude"

    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_equals "0" "$?" "install block must not fail on a foreign launcher"

    # The foreign wrapper is gone, replaced by a real installer launcher…
    assert_equals "$SANDBOX_HOME/.local/share/claude/versions/2.1.210" \
        "$(readlink "$SANDBOX_HOME/.local/bin/claude")" \
        "launcher must be the installer's symlink into versions/"
    # …and the marker records the request, so the next start skips the install.
    # SH-2: the marker is a SET keyed by request, not the single-valued
    # .cco-claude-channel file (U1-D1: no legacy handling of the old name).
    assert_file_exists "$MARKER_DIR/latest" \
        "a successful install must record its request in the marker set"
    # The rename-aside is a mechanism, not a leftover: on success the displaced
    # launcher is unlinked, or the shared bin dir accumulates one .cco-prev per
    # re-pin for every project on the machine.
    assert_file_not_exists "$PREV_LAUNCHER" \
        "the renamed-aside launcher must be removed once the install succeeds"
}

test_entrypoint_install_replaces_dangling_launcher() {
    # A launcher symlinked at a version that no longer exists (share/ wiped, or
    # a half-finished install): -x is false → reinstall, and the stale symlink
    # must not block it.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    ln -sfn "$SANDBOX_HOME/.local/share/claude/versions/1.0.0" \
        "$SANDBOX_HOME/.local/bin/claude"

    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_equals "0" "$?" "install block must not fail on a dangling launcher"
    assert_equals "$SANDBOX_HOME/.local/share/claude/versions/2.1.210" \
        "$(readlink "$SANDBOX_HOME/.local/bin/claude")" \
        "dangling launcher must be replaced by the fresh install"
}

test_entrypoint_install_replaces_foreign_launcher_dir() {
    # Docker Desktop auto-creates a DIRECTORY when a bind-mount source is missing;
    # a directory at the launcher path must not survive either — the rename-aside
    # has to displace a directory, not just a file.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    mkdir -p "$SANDBOX_HOME/.local/bin/claude/stray"

    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_equals "0" "$?" "install block must not fail on a directory at the launcher path"
    assert_equals "$SANDBOX_HOME/.local/share/claude/versions/2.1.210" \
        "$(readlink "$SANDBOX_HOME/.local/bin/claude")" \
        "directory at the launcher path must be replaced by the fresh install"
    assert_dir_not_exists "$PREV_LAUNCHER" \
        "the renamed-aside directory must be removed once the install succeeds"
}

# ── 2. No regression: the install stays one-time per cache ────────────

test_entrypoint_install_skipped_when_present_and_unchanged() {
    # A healthy install + a marker matching the request → no reinstall at all
    # (the auto-updater owns currency from here — ADR-0039). This is what the
    # rename-aside must never reach: it would displace a live launcher.
    #
    # The fixture is built by RUNNING the block, not hand-written: the marker set
    # is the implementation's own, so this test asserts the install condition and
    # never a guess at what a marker file contains.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "fixture: the first start must leave a healthy launcher"
    : > "$INSTALL_LOG"

    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1

    assert_empty "$(cat "$INSTALL_LOG")" \
        "installer must not run when the binary is present and the request is unchanged"
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "a healthy launcher must survive untouched"
}

test_entrypoint_install_reruns_when_channel_changes() {
    # The marker — not `claude --version` — is what makes the config knob
    # (`cco build --claude-version stable`) actually re-pin: a bare channel
    # string is not comparable to a version number.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    : > "$INSTALL_LOG"

    CLAUDE_CODE_VERSION=stable bash "$BLOCK" >/dev/null 2>&1

    assert_file_contains "$INSTALL_LOG" "stable"
    assert_equals "$VERSIONS/2.0.0" "$(readlink "$LAUNCHER")" \
        "re-pin must repoint the launcher at the newly requested channel"
    assert_file_exists "$MARKER_DIR/stable" \
        "the new request must be added to the marker set"
    # SH-2's core: the set ACCUMULATES. The old request is not overwritten, which
    # is what stops A → B → A reinstalling forever.
    assert_file_exists "$MARKER_DIR/latest" \
        "re-pinning must not erase the marker of the previously installed request"
}

# ── 3. The failure path still fails loudly, with a way out ────────────

test_entrypoint_install_fatal_names_the_reset_command() {
    # When the installer genuinely fails (no network), the block must exit
    # non-zero AND name the escape hatch — the old message only mentioned the
    # network, leaving a corrupt cache looking like an outage.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    printf '#!/bin/bash\nexit 1\n' > "$tmpdir/mockbin/fake-install.sh"
    chmod +x "$tmpdir/mockbin/fake-install.sh"

    local rc=0
    CCO_OUTPUT=$(CLAUDE_CODE_VERSION=latest bash "$BLOCK" 2>&1) || rc=$?

    assert_equals "1" "$rc" "a failed install must stay FATAL"
    assert_output_contains "FATAL"
    assert_output_contains "cco build --no-cache"
    # No marker on failure — the next start must retry the install.
    assert_file_not_exists "$MARKER_DIR/latest"
    # And no lock on failure either: a mutex leaked on the FATAL path blocks the
    # next start of every project on the machine until it ages out.
    assert_dir_not_exists "$LOCK_DIR" \
        "the mutex must be released even when the install fails"
}

# ── 4. §SH-1a — the mutex, and the re-check inside it ─────────────────

test_entrypoint_install_lock_serialises_two_sessions() {
    # Two real acquirers, not a hand-built fixture: session 1 takes the mutex and
    # stays inside it; session 2 arrives mid-install. The design's two claims are
    # measured together because they are one mechanism —
    #   (SH-1a) while 1 holds the mutex, 2 does not install;
    #   (SH-1  ) 2 re-evaluates the install condition INSIDE the lock, so once it
    #           gets in it finds the launcher present and installs NOTHING.
    # Hence the total is ONE install for two sessions, not two.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    _block_start_bg CLAUDE_CODE_VERSION=latest INSTALL_SLEEP=5
    local pid1="$BLOCK_PID"
    # No mutex at all is a hard stop, not a degraded run: without it the timings
    # below measure nothing, and a pile of derived failures hides the one fact.
    _wait_for_lock 10 \
        || { fail "session 1 never created the mutex at $LOCK_DIR"; return 1; }

    _block_start_bg CLAUDE_CODE_VERSION=latest
    local pid2="$BLOCK_PID" out2="$BLOCK_OUT"

    # Mid-flight: session 1 is inside its install, session 2 must be waiting.
    sleep 2
    assert_equals "1" "$(wc -l < "$INSTALL_LOG" | tr -d ' ')" \
        "session 2 must not install while session 1 holds the mutex"
    kill -0 "$pid2" 2>/dev/null \
        || fail "session 2 exited while session 1 still held the mutex — it did not wait"

    # M10 is a message to the USER of a session that is visibly hanging, so it is
    # not behind CCO_DEBUG=1 (the harness's _log carries the real gate).
    local m10; m10=$(grep -F 'another session is installing Claude Code' "$out2" || true)
    [ -n "$m10" ] \
        || fail "M10 must be emitted, ungated, while waiting for the mutex; got: $(cat "$out2")"
    case "$m10" in
        *180*) ;;
        *) fail "M10 must name the ruled 180 s wait budget (U1-D2); got: $m10" ;;
    esac

    local rc1=0 rc2=0
    _wait_block "$pid1" 30 || rc1=$?
    _wait_block "$pid2" 60 || rc2=$?
    assert_equals "0" "$rc1" "session 1 (the installer) must succeed; 124 = it never finished"
    assert_equals "0" "$rc2" "session 2 must start once the mutex is released; 124 = it sat out the wait budget"

    assert_equals "1" "$(wc -l < "$INSTALL_LOG" | tr -d ' ')" \
        "two sessions racing one shared install dir must produce exactly ONE install"
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "the launcher must be the one session 1 installed"
    assert_dir_not_exists "$LOCK_DIR" "the mutex must be released when the block ends"
}

test_entrypoint_install_stale_lock_is_reclaimed() {
    # A container that dies mid-install leaves its lock behind. Nothing unlinks
    # it, so a lock older than the install budget must be RECLAIMED — otherwise
    # one crash makes every later start on the machine sit out the wait budget
    # before it can install anything.
    #
    # The fixture is the implementation's OWN lock, snapshotted from inside the
    # critical section, so nothing here depends on guessing the body's shape.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    local snapshot="$tmpdir/lock-snapshot"
    LOCK_SNAPSHOT="$snapshot" CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_dir_exists "$snapshot" \
        "the block took no mutex to snapshot — SH-1's lock is missing"

    # Replay the crash: install due again, and the dead session's lock still there.
    rm -rf "$LAUNCHER" "$MARKER_DIR"
    : > "$INSTALL_LOG"
    cp -R "$snapshot" "$LOCK_DIR"

    # Phase 1 — 250 s, INSIDE the staleness budget, so it must not be reclaimed
    # ON ARRIVAL. That is the whole of the claim, and the limit is deliberate: the
    # same lock IS reclaimed once the 180 s wait budget expires (see
    # `lock_held_past_the_wait_budget_is_reclaimed`), so "waited on" here means
    # only "for the 3 s this phase samples", never "waited on indefinitely".
    #
    # A staleness budget set too low is the MIRROR of SH-1's own defect: a session
    # that steals a live installer's lock puts two installers on one shared dir
    # and reopens the window SH-1 exists to close. Without this phase the reclaim
    # below passes under any budget at all (400 s is stale for 60 s just as much
    # as for 300 s), so the constant would be unmeasured on one side.
    _age_lock "$LOCK_DIR" 250
    _block_start_bg CLAUDE_CODE_VERSION=latest
    local waiter="$BLOCK_PID"
    sleep 3
    assert_empty "$(cat "$INSTALL_LOG")" \
        "a lock 250 s old is inside the 300 s budget: it must not be reclaimed on arrival"
    kill -0 "$waiter" 2>/dev/null \
        || fail "the block stopped waiting on arrival at a lock still inside the 300 s budget"
    kill -9 "$waiter" 2>/dev/null || true
    wait "$waiter" 2>/dev/null || true

    # Phase 2 — past 300 s. Nothing will ever unlink this lock, so it is reclaimed.
    _age_lock "$LOCK_DIR" 400
    _block_start_bg CLAUDE_CODE_VERSION=latest
    local pid="$BLOCK_PID" rc=0
    _wait_block "$pid" 30 || rc=$?

    assert_equals "0" "$rc" \
        "a lock aged past 300 s must be reclaimed, not waited on (rc 124 = the block waited)"
    assert_file_contains "$INSTALL_LOG" "latest"
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "after reclaiming a stale lock the install must actually happen"
    assert_dir_not_exists "$LOCK_DIR" "the reclaimed mutex must be released again"
}

test_entrypoint_install_lock_held_past_the_wait_budget_is_reclaimed() {
    # A lock still held when the 180 s wait budget expires is RECLAIMED, once, and
    # the waiter goes on to hold a lock of its own. The alternative — install
    # beside it unprotected — leaves the corpse in place, so the cost is the
    # MACHINE'S and not the first waiter's: every later start pays the whole
    # budget again and also installs unprotected, until the lock ages out at
    # 300 s. The observable that separates the two is therefore not "did the
    # install happen" (it happens either way) but WHAT IS LEFT BEHIND.
    #
    # ⚠ HOW THIS IS REACHED IN BOUNDED TIME, and what it costs.
    # There is deliberately no env override for the budgets (U1-D2), so the
    # honest way to reach the expiry is to wait 180 s — which is not a test. The
    # budget is counted in ITERATIONS of the wait loop (`sleep 1; waited++`), so
    # `sleep` is doubled to a no-op for the block alone and the 180 iterations
    # run in milliseconds. This is the same seam the file already uses for curl,
    # gosu and chown: a test double on PATH, never a change to production code —
    # CLAUDE_LOCK_WAIT keeps its real value of 180 throughout.
    # The price is one coupling, stated plainly: the test assumes the budget is
    # counted per sleep, not from a wall clock. If the loop is ever rewritten to
    # measure elapsed time with `date`, a no-op sleep spins instead of advancing
    # and this test TIMES OUT rather than passing — see the rc-124 message.
    # PATH is scoped to the block's own invocation so the suite's own polling
    # loops keep the real sleep and cannot spin.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    # A byte-real lock to plant, taken from the block's own critical section.
    local snapshot="$tmpdir/lock-snapshot"
    LOCK_SNAPSHOT="$snapshot" CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_dir_exists "$snapshot" \
        "the block took no mutex to snapshot — SH-1's lock is missing"

    # Install due again, and a lock planted in the way. It is FRESH by
    # construction: staleness must not be what reclaims it, or this test would
    # measure the arrival path it shares a file with. The sentinel is how "the
    # lock present during the install" is told apart from "the lock we planted",
    # without reading the body's fields at all.
    rm -rf "$LAUNCHER" "$MARKER_DIR"
    : > "$INSTALL_LOG"
    cp -R "$snapshot" "$LOCK_DIR"
    : > "$LOCK_DIR/cco-test-corpse"

    mkdir -p "$tmpdir/nosleep"
    printf '#!/bin/bash\nexit 0\n' > "$tmpdir/nosleep/sleep"
    chmod +x "$tmpdir/nosleep/sleep"

    local held="$tmpdir/lock-during-install"
    _block_start_bg CLAUDE_CODE_VERSION=latest \
        PATH="$tmpdir/nosleep:$PATH" LOCK_SNAPSHOT="$held"
    local pid="$BLOCK_PID" out="$BLOCK_OUT" rc=0
    _wait_block "$pid" 60 || rc=$?

    assert_equals "0" "$rc" \
        "the block must finish; rc 124 = it never reached the expiry (is the wait budget still counted per sleep?)"

    # It reclaimed on the BUDGET, not on staleness — the two paths are different
    # branches and only this message distinguishes them.
    assert_file_contains "$out" "the install lock has been held for more than 180s; reclaiming it"
    assert_file_not_contains "$out" "proceeding without it" \
        "reclaim-and-hold must not fall through to the unprotected path"

    # It installed while holding a lock of ITS OWN — not beside the planted one.
    assert_dir_exists "$held" \
        "the reclaiming session must install under a lock, not unprotected"
    assert_file_not_exists "$held/cco-test-corpse" \
        "the lock held during the install must be a fresh one, not the reclaimed corpse"

    # THE observable: the planted lock is gone. Under the give-up path it is still
    # here, and every later start pays the full budget again because of it.
    assert_dir_not_exists "$LOCK_DIR" \
        "a lock reclaimed past the wait budget must be gone when the block returns"

    assert_file_contains "$INSTALL_LOG" "latest"
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "the reclaiming session must complete the install it waited for"
}

test_entrypoint_install_unreclaimable_lock_still_starts_the_session() {
    # The other exit from the same branch, and the one that must never become a
    # refusal: when the lock cannot be reclaimed either, the block installs
    # UNPROTECTED and says so. A rare concurrent install is a lesser failure than
    # a session that does not start — so the degraded path is measured for what
    # it guarantees (the session starts) as much as for what it announces.
    #
    # An unremovable lock is made deterministically, not simulated: a directory
    # the owner cannot write cannot have its contents unlinked, so `rm -rf` on it
    # fails as this user. Same bounded-time seam as the test above.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    local snapshot="$tmpdir/lock-snapshot"
    LOCK_SNAPSHOT="$snapshot" CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    assert_dir_exists "$snapshot" \
        "the block took no mutex to snapshot — SH-1's lock is missing"

    rm -rf "$LAUNCHER" "$MARKER_DIR"
    : > "$INSTALL_LOG"
    cp -R "$snapshot" "$LOCK_DIR"
    chmod 500 "$LOCK_DIR"

    mkdir -p "$tmpdir/nosleep"
    printf '#!/bin/bash\nexit 0\n' > "$tmpdir/nosleep/sleep"
    chmod +x "$tmpdir/nosleep/sleep"

    _block_start_bg CLAUDE_CODE_VERSION=latest PATH="$tmpdir/nosleep:$PATH"
    local pid="$BLOCK_PID" out="$BLOCK_OUT" rc=0
    _wait_block "$pid" 60 || rc=$?
    chmod 700 "$LOCK_DIR" 2>/dev/null || true   # so the tmpdir can be cleaned up

    assert_equals "0" "$rc" \
        "an unreclaimable lock must not stop the session starting; rc 124 = it never reached the expiry"
    assert_file_contains "$out" "could not obtain the install lock after 180s; proceeding without it"
    assert_file_contains "$INSTALL_LOG" "latest"
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "the degraded path must still complete the install"
    # What could not be taken is left alone: never destroy a lock we do not hold.
    assert_dir_exists "$LOCK_DIR" \
        "a lock the block failed to reclaim must be left where it is"
}

# ── 5. §SH-1c — a failed install restores what it displaced ───────────

test_entrypoint_failed_install_restores_the_previous_launcher() {
    # The machine-wide outage, in one test. A session re-pins, the install fails,
    # and the launcher it cleared out of the way was the SHARED one — so before
    # SH-1 every project on the machine was left with no launcher at all, until
    # someone ran `cco build --no-cache`. Rename aside, restore on failure.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    # A previous session's healthy launcher, built by the block itself.
    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1
    local before; before=$(_launcher_fingerprint "$LAUNCHER")
    assert_equals "symlink:$VERSIONS/2.1.210" "$before" \
        "fixture: the first start must leave a healthy launcher"

    # Now a re-pin whose install fails.
    printf '#!/bin/bash\nexit 1\n' > "$tmpdir/mockbin/fake-install.sh"
    chmod +x "$tmpdir/mockbin/fake-install.sh"

    local rc=0
    CCO_OUTPUT=$(CLAUDE_CODE_VERSION=stable bash "$BLOCK" 2>&1) || rc=$?

    # The launcher is byte-identical to the one that was there before.
    assert_equals "$before" "$(_launcher_fingerprint "$LAUNCHER")" \
        "a failed install must restore the launcher it displaced, byte for byte"
    [ -x "$LAUNCHER" ] \
        || fail "the restored launcher must still be usable, not just present"
    assert_file_not_exists "$PREV_LAUNCHER" \
        "the rename-aside must be undone, not left beside the launcher"

    # …and ADR-0039's contract is unchanged: still non-zero, still says how out.
    assert_equals "1" "$rc" "a failed install must stay FATAL"
    assert_output_contains "install failed; restored the previous launcher"   # M11
    assert_output_contains "FATAL"
    assert_output_contains "cco build --no-cache"

    # A failed install records nothing, and holds nothing.
    assert_file_not_exists "$MARKER_DIR/stable" \
        "a failed install must not record its request — the next start has to retry"
    assert_dir_not_exists "$LOCK_DIR" \
        "the mutex must be released on the failure path too"
}

# ── 6. §SH-2 — the marker is a set two requests cannot flip ───────────

test_entrypoint_install_marker_is_a_set_of_requests() {
    # The livelock: with ONE marker holding ONE request, alternating projects
    # (A pins 2.1.259, B follows `latest`) reinstall on every single start,
    # forever. With a SET keyed by request, A → B → A installs twice and then
    # stops: the third start finds a marker for its own request and a launcher
    # that is present, which is the whole install condition.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _setup_install_sandbox "$tmpdir"

    local rc=0
    CLAUDE_CODE_VERSION=2.1.259 bash "$BLOCK" >/dev/null 2>&1 || rc=$?
    assert_equals "0" "$rc" "start A must succeed"
    CLAUDE_CODE_VERSION=latest bash "$BLOCK" >/dev/null 2>&1 || rc=$?
    assert_equals "0" "$rc" "start B must succeed"
    CLAUDE_CODE_VERSION=2.1.259 bash "$BLOCK" >/dev/null 2>&1 || rc=$?
    assert_equals "0" "$rc" "start A again must succeed"

    assert_equals "2" "$(wc -l < "$INSTALL_LOG" | tr -d ' ')" \
        "A → B → A must perform exactly two installs; three means the marker still holds one request"
    assert_equals "2.1.259
latest" "$(cat "$INSTALL_LOG")" \
        "the two installs must be A then B — the third start installs nothing"

    # Both requests are remembered, at once.
    assert_file_exists "$MARKER_DIR/2.1.259" "the marker set must keep request A"
    assert_file_exists "$MARKER_DIR/latest"  "the marker set must keep request B"

    # The named residual, asserted so it stays deliberate: A's third start does
    # NOT re-point the launcher at A's version. It runs what B installed. The
    # design reports that (whoami's `requested:` / `running:`), it does not
    # enforce it — enforcing would restore the livelock this test measures.
    assert_equals "$VERSIONS/2.1.210" "$(readlink "$LAUNCHER")" \
        "a start whose request is already in the set must not re-install to re-point the launcher"
}
