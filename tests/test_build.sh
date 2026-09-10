#!/usr/bin/env bash
# tests/test_build.sh — cco build command tests
#
# Regression for the writer/reader path mismatch (2026-06-26): `cco init` /
# `cco init --migrate` write the global extension files (setup.sh,
# setup-build.sh, mcp-packages.txt) to the ~/.cco TOP LEVEL (design §2.3),
# but `cco build` used to read them from ~/.cco/global (a legacy-vault remnant),
# so global build-time customization was silently inert. These tests pin the
# reader to the top-level location and prove the legacy global/ path is NOT used.
#
# The docker build is exercised against the mock docker (mocks.sh), which logs
# every invocation (incl. --build-arg values) to $DOCKER_CALL_LOG.

test_build_reads_global_extensions_from_cco_toplevel() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    # Correct (shipped/design) location: ~/.cco top level.
    printf 'echo TOPLEVEL_BUILD_MARKER\n' > "$HOME/.cco/setup-build.sh"
    printf '@test/mcp-toplevel\n'         > "$HOME/.cco/mcp-packages.txt"
    # Legacy decoy under the defunct ~/.cco/global/ — must NOT be read by the build
    # (it reads the flat ~/.cco top level; ADR-0028 removed the global/ wrapper).
    mkdir -p "$HOME/.cco/global"
    printf 'echo GLOBAL_DECOY_MARKER\n'   > "$HOME/.cco/global/setup-build.sh"
    printf '@test/mcp-global-decoy\n'      > "$HOME/.cco/global/mcp-packages.txt"

    run_cco build

    assert_file_contains     "$DOCKER_CALL_LOG" "TOPLEVEL_BUILD_MARKER"
    assert_file_contains     "$DOCKER_CALL_LOG" "@test/mcp-toplevel"
    assert_file_not_contains "$DOCKER_CALL_LOG" "GLOBAL_DECOY_MARKER"
    assert_file_not_contains "$DOCKER_CALL_LOG" "@test/mcp-global-decoy"
}

test_build_setup_build_preferred_over_runtime_setup() {
    # setup-build.sh (build-time) wins over setup.sh (runtime) when both exist,
    # and both are read from the ~/.cco top level.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    printf 'echo BUILD_TIME_MARKER\n'   > "$HOME/.cco/setup-build.sh"
    printf 'echo RUNTIME_ONLY_MARKER\n' > "$HOME/.cco/setup.sh"

    run_cco build

    assert_file_contains     "$DOCKER_CALL_LOG" "BUILD_TIME_MARKER"
    assert_file_not_contains "$DOCKER_CALL_LOG" "RUNTIME_ONLY_MARKER"
}

test_build_no_global_extensions_is_clean() {
    # With no global setup/mcp files, build still runs (no SETUP_BUILD/ MCP args).
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    run_cco build

    assert_file_contains     "$DOCKER_CALL_LOG" "build"
    assert_file_not_contains "$DOCKER_CALL_LOG" "SETUP_BUILD_SCRIPT_CONTENT"
}

# ── Claude Code native install: build-arg + cache reset (ADR-0039) ──

test_build_bakes_claude_version_latest_by_default() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    run_cco build
    assert_file_contains "$DOCKER_CALL_LOG" "CLAUDE_CODE_VERSION=latest"
}

test_build_bakes_claude_version_from_config_knob() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    printf 'stable\n' > "$HOME/.cco/claude-version"
    run_cco build
    assert_file_contains "$DOCKER_CALL_LOG" "CLAUDE_CODE_VERSION=stable"
}

test_build_claude_version_flag_overrides_knob() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    printf 'stable\n' > "$HOME/.cco/claude-version"
    run_cco build --claude-version 1.2.3
    assert_file_contains     "$DOCKER_CALL_LOG" "CLAUDE_CODE_VERSION=1.2.3"
    assert_file_not_contains "$DOCKER_CALL_LOG" "CLAUDE_CODE_VERSION=stable"
}

test_build_no_cache_resets_install_cache() {
    # --no-cache clears the native-install CONTENTS so the next start reinstalls
    # (the entrypoint installs when the binary is absent). It must PRESERVE the
    # bin/ and share/ directory NODES — they are Docker Desktop bind-mount sources,
    # and removing them triggers a macOS VirtioFS stale-share bug that breaks the
    # next `cco start` with "mount source path … no such file or directory".
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    local install_dir="$CCO_CACHE_HOME/claude-install"
    mkdir -p "$install_dir/bin" "$install_dir/share/claude"
    printf 'fake-binary\n' > "$install_dir/bin/claude"
    printf 'state\n' > "$install_dir/share/claude/state.json"

    run_cco build --no-cache
    # The install is emptied (binary gone → fresh install next start)…
    assert_file_not_exists "$install_dir/bin/claude"
    assert_file_not_exists "$install_dir/share/claude/state.json"
    # …but the bind-mount source dirs survive (VirtioFS-safe).
    assert_dir_exists "$install_dir/bin"
    assert_dir_exists "$install_dir/share"
}

test_build_without_no_cache_keeps_install_cache() {
    # A plain build must NOT touch an existing install cache.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    local install_dir="$CCO_CACHE_HOME/claude-install"
    mkdir -p "$install_dir/bin"
    printf 'fake-binary\n' > "$install_dir/bin/claude"

    run_cco build
    assert_file_exists "$install_dir/bin/claude"
}

# ── V1-F3 ≡ V5-8: build provenance baked into the image ─────────────────────────
# The e2e §4 template has an "Image built from: <branch @ sha>" field that NO session
# could fill, because nothing in the image records what it was built from. That field
# exists precisely BECAUSE v2's cycle-0 was built from the wrong branch and the whole
# round's results had to be discarded. Launch rule 0 is only self-verifying if the
# answer lives in the image. `.git/` is excluded from the build context (.dockerignore),
# so this MUST arrive as a build arg — the Dockerfile cannot derive it.
# ⚠ FAILS on pre-fix: no CCO_BUILD_REF anywhere.

test_build_ref_is_branch_at_sha() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    local repo="$tmpdir/repo"; mkdir -p "$repo"
    ( cd "$repo" && git init -q -b trunk && git config user.email t@t && git config user.name t \
      && git commit -q --allow-empty -m x ) || { fail "fixture git repo failed"; return 1; }

    local out
    out=$( source "$REPO_ROOT/lib/colors.sh"; source "$REPO_ROOT/lib/utils.sh"
           source "$REPO_ROOT/lib/cmd-build.sh"; _cco_build_ref "$repo" )
    [[ "$out" == trunk@* ]] || fail "expected 'trunk@<sha>', got: $out" || return 1
    [[ "${out#trunk@}" =~ ^[0-9a-f]{7,}$ ]] \
        || fail "expected a short sha after '@', got: $out" || return 1
    return 0
}

# Fail-SAFE, never fail-closed: provenance is diagnostic, so a missing .git (an npm
# install, a tarball) must degrade to a legible marker and NEVER break `cco build`.
test_build_ref_unknown_outside_a_git_repo() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    mkdir -p "$tmpdir/plain"

    local out
    out=$( source "$REPO_ROOT/lib/colors.sh"; source "$REPO_ROOT/lib/utils.sh"
           source "$REPO_ROOT/lib/cmd-build.sh"; _cco_build_ref "$tmpdir/plain" )
    [[ "$out" == "unknown" ]] || fail "expected 'unknown' outside a git repo, got: $out" || return 1
    return 0
}

test_build_passes_build_ref_as_build_arg() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    run_cco build
    assert_file_contains "$DOCKER_CALL_LOG" "CCO_BUILD_REF="
}

# §ID-4's other half: the label can only carry what the build passes in, and the
# value must come from the SINGLE producer (_cco_version) — never a second reader of
# package.json, which is how three call sites came to answer one question three ways.
#
# ⚠ The assertion is on the VALUE, not on the flag's presence: `CCO_VERSION=` with an
# empty right-hand side would satisfy a presence check while baking a label that
# says nothing, and an empty label is exactly what the classifier must read as
# `unknown` rather than as agreement. `_cco_version` prints nothing when it cannot
# answer, so the caller renders the fail-safe marker — either way the arg is
# non-empty, which is what makes the end-user tier reachable at all.
test_build_passes_cco_version_from_the_single_producer() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_with_containers "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"

    # Asked of the producer itself, so the test cannot drift from package.json.
    local want
    want=$( source "$REPO_ROOT/lib/colors.sh"; source "$REPO_ROOT/lib/utils.sh"
            _cco_version )
    [[ -n "$want" ]] \
        || fail "fixture broken: _cco_version() produced nothing to assert on" || return 1

    run_cco build
    assert_file_contains "$DOCKER_CALL_LOG" "CCO_VERSION=$want"
}

# The arg is only useful if the Dockerfile actually persists it. Static, because the
# real build cannot run hermetically — this is the half of V1-F3 that a suite CAN pin;
# the other half is the §6 gate (a live `cco build`, then read /opt/cco/BUILD).
test_dockerfile_persists_build_ref() {
    assert_file_contains "$REPO_ROOT/Dockerfile" "ARG CCO_BUILD_REF"
    assert_file_contains "$REPO_ROOT/Dockerfile" "/opt/cco/BUILD"
}

# A11 / FI-80, half 2 + §ID-4: the image must ALSO carry its identity as OCI LABELs.
# Inside a cco session `docker run` returns rc 0 with EMPTY stdout (only the exit code
# crosses — FI-82) while `docker image inspect` returns real output, so the labels are
# the only container-free identity channel that answers from BOTH the host and a
# session:
#   docker image inspect claude-orchestrator:latest \
#     --format '{{index .Config.Labels "cco.build-ref"}}'
# Static, for the same reason as its sibling above: the real build cannot run
# hermetically. Namespace is `cco.` — the one the container labels already publish
# (lib/utils.sh) — not a second one.
#
# TWO fields, ONE assertion (design §ID-4: "extend that test, do not write a second
# one"). `cco.build-ref` discriminates between COMMITS — the developer's oracle, and
# structurally uncomputable for an end user whose REPO_ROOT has no `.git`.
# `cco.version` discriminates ACROSS RELEASES — the end user's. Both are baked the
# same way and both fail the same way, so the body below is a parameter away from
# being said twice, and a second copy is how the second field would keep a defect the
# first one had fixed.
#
# What it catches, and why a static test is the only instrument that can:
#   • a LABEL placed BEFORE its ARG — accepted by the builder, bakes EMPTY
#   • a LABEL in a LATER STAGE than its ARG — an ARG is stage-scoped, same failure
#   • a LABEL carrying a LITERAL — satisfies presence while freezing one build's
#     identity into every future image
# All three produce an image that ANSWERS, wrongly, which is worse than one that
# cannot answer: the divergence classifier reads a wrong answer as agreement.
_tb_assert_label_after_arg() {
    local arg="$1" key="$2"
    local df="$REPO_ROOT/Dockerfile"
    # Line numbers are read WITHOUT a pipeline: the status of `grep | head` is head's,
    # so a grep that matched nothing would report success and leave an empty value.
    local label_hit arg_hit from_hit label_ln arg_ln from_ln
    label_hit=$(grep -nE "^[[:space:]]*LABEL[[:space:]].*${key//./\\.}" "$df" || true)
    [[ -n "$label_hit" ]] \
        || fail "Dockerfile must declare LABEL $key" || return 1
    label_hit=${label_hit%%$'\n'*}
    label_ln=${label_hit%%:*}

    # It must INTERPOLATE the arg. A literal value would bake this build's identity
    # into every future image.
    [[ "$label_hit" == *"\$$arg"* || "$label_hit" == *"\${$arg}"* ]] \
        || fail "LABEL $key must interpolate \$$arg, got: $label_hit" || return 1

    arg_hit=$(grep -nE "^[[:space:]]*ARG[[:space:]]+$arg" "$df" || true)
    [[ -n "$arg_hit" ]] || fail "Dockerfile must declare ARG $arg" || return 1
    arg_hit=${arg_hit%%$'\n'*}
    arg_ln=${arg_hit%%:*}

    # THE failure this static test exists to catch: a LABEL placed before the ARG is
    # accepted by the builder and silently bakes an EMPTY value.
    [[ $arg_ln -lt $label_ln ]] \
        || fail "LABEL $key must come AFTER ARG $arg (arg=$arg_ln, label=$label_ln) — before it, the interpolation resolves to empty" || return 1

    # Same reason, same failure: an ARG is stage-scoped, so a LABEL in a later stage
    # than its ARG also interpolates to empty. Both must sit in the final stage.
    from_hit=$(grep -nE '^FROM[[:space:]]' "$df" || true)
    [[ -n "$from_hit" ]] || fail "fixture broken: no FROM line in the Dockerfile" || return 1
    from_ln=$(printf '%s\n' "$from_hit" | tail -1)
    from_ln=${from_ln%%:*}
    [[ $arg_ln -gt $from_ln && $label_ln -gt $from_ln ]] \
        || fail "ARG $arg ($arg_ln) and LABEL $key ($label_ln) must both be in the final stage (last FROM at $from_ln) — an ARG does not cross stages" || return 1
    return 0
}

test_dockerfile_labels_its_identity_fields_after_their_args() {
    _tb_assert_label_after_arg CCO_BUILD_REF cco.build-ref || return 1
    # §ID-4. Without this field GC-1(A)'s end-user tier could never fire — an
    # unreachable guard — because `cco.build-ref` is uncomputable off a checkout.
    _tb_assert_label_after_arg CCO_VERSION cco.version || return 1
    return 0
}

# ── P0 / M0: the build announces its SOURCE, not just its target ────────────────
#
# Design: environment/design/session-execution-identity.md §P0, message table row M0,
# contract row P0. Verbatim: `Building '<image>' from <build-ref> (<REPO_ROOT>)`.
#
# What it is for: `cco build` used to name only the image it was about to overwrite,
# so a build run by an npm-installed cco while the maintainer stood in a clone looked
# IDENTICAL to a build of that clone — the incident behind FI-86. The build ref and
# REPO_ROOT together are what discriminate, and the announcement has to arrive BEFORE
# the `docker build` or it answers a question the user can no longer act on.
#
# No image is built: the mock docker below shadows the real one on PATH (the idiom the
# rest of this file already uses) and additionally announces itself on stderr, so the
# ORDERING of the message against the build call is observable in one captured stream.
_mock_docker_announcing_build() {
    local dir="$1"
    mkdir -p "$dir"
    cat > "$dir/docker" <<'MOCK'
#!/usr/bin/env bash
[[ -n "${DOCKER_CALL_LOG:-}" ]] && echo "$*" >> "${DOCKER_CALL_LOG}"
case "$1" in
    info)  exit 0 ;;
    build) echo "MOCK_DOCKER_BUILD_INVOKED" >&2 ;;
    ps)    ;;
    stop)  ;;
    image) exit 0 ;;
    *)     exit 0 ;;
esac
MOCK
    chmod +x "$dir/docker"
}

test_build_announces_image_ref_and_repo_root_before_building() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_announcing_build "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"
    # A distinctive tag, so "the message names the image" cannot be satisfied by the
    # default name appearing somewhere else in the chronicle.
    export CCO_IMAGE_NAME="cco-p0-probe:test"

    # The ref comes from the SAME producer the message calls — never a literal. It may
    # legitimately resolve to `unknown` (no git, no repo); the assertion holds either
    # way, because what it measures is that the message CARRIES the producer's answer.
    local want_ref
    want_ref=$( source "$REPO_ROOT/lib/colors.sh"; source "$REPO_ROOT/lib/utils.sh"
                source "$REPO_ROOT/lib/cmd-build.sh"; _cco_build_ref )
    [[ -n "$want_ref" ]] \
        || fail "fixture broken: _cco_build_ref() produced nothing to assert on" || return 1

    local rc=0
    bash "$REPO_ROOT/bin/cco" build >"$tmpdir/out" 2>"$tmpdir/err" || rc=$?
    [[ $rc -eq 0 ]] || fail "P0: the announcement must not change the build's outcome, got rc=$rc:"$'\n'"$(cat "$tmpdir/err")" || return 1

    local err; err=$(cat "$tmpdir/err")
    # M0 is level `info` → stderr. Locate it once; the three component assertions are
    # then made against THAT line, so they also prove the three facts arrive together.
    local hit m0_ln m0_line
    hit=$(grep -n -- "Building " <<< "$err" | head -1)
    [[ -n "$hit" ]] \
        || fail "P0: no build announcement on stderr at all:"$'\n'"${err:-<empty>}" || return 1
    m0_ln=${hit%%:*}; m0_line=${hit#*:}

    [[ "$m0_line" == *"'cco-p0-probe:test'"* ]] \
        || fail "P0/M0 must name the IMAGE it is about to write, got: $m0_line" || return 1
    [[ "$m0_line" == *"from $want_ref"* ]] \
        || fail "P0/M0 must name the BUILD REF it bakes ($want_ref) — without it an npm cco building from elsewhere is indistinguishable from a build of the tree you are standing in (FI-86), got: $m0_line" || return 1
    [[ "$m0_line" == *"($REPO_ROOT)"* ]] \
        || fail "P0/M0 must name REPO_ROOT ($REPO_ROOT) — the tree the image is actually built FROM, got: $m0_line" || return 1

    # …and it must arrive BEFORE the build, not alongside its output.
    local dhit db_ln
    dhit=$(grep -n -- "MOCK_DOCKER_BUILD_INVOKED" <<< "$err" | head -1)
    [[ -n "$dhit" ]] \
        || fail "fixture broken: the mock docker was never asked to build, so ordering measures nothing" || return 1
    db_ln=${dhit%%:*}
    [[ $m0_ln -lt $db_ln ]] \
        || fail "P0: the announcement must precede the 'docker build' (line $m0_ln vs $db_ln) — after it, the user learns which tree was baked only once it already was" || return 1

    # Level, not just presence: `info` is stderr, so stdout stays machine-readable.
    grep -qFe "Building " "$tmpdir/out" \
        && { fail "P0/M0 is level info (ADR-0059) → stderr; stdout must stay clean, got: $(cat "$tmpdir/out")"; return 1; }
    return 0
}

# ── D23 on the third gated verb: `cco build --yes` ──────────────────
#
# Design §PB-5 row 3 lists "`--yes` / `CCO_ASSUME_YES=1`" as the opt-out from the
# overwrite confirmation, but `cmd_build`'s parser `die`d on any unknown option, so
# only the env var ever reached the gate. A user who learned the flag on `cco start`
# and typed it here got `Unknown option: --yes` — on a flag the design says exists.
#
# ⚠ DECLARED LIMIT. What this measures is that the flag is ACCEPTED and reaches the
# gate without changing the build's outcome. It does NOT measure the prompt being
# skipped: that needs a real terminal, and the suite forces `_cco_have_tty` false
# (CCO_NONINTERACTIVE) precisely so a prompt whose text a capture swallowed cannot
# hang it. The suppression itself is `_cco_warn_gate`'s own contract and is measured
# where it lives — tests/test_warn_capture.sh, `…_honours_assume_yes_without_reading
# _the_answer`, which queues an `a` and proves the answer is never read.
test_build_accepts_the_yes_flag_in_both_spellings() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    local mock_bin="$tmpdir/mockbin"
    setup_mocks "$mock_bin"
    _mock_docker_announcing_build "$mock_bin"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"

    local spelling rc err
    for spelling in --yes -y; do
        : > "$DOCKER_CALL_LOG"
        rc=0
        bash "$REPO_ROOT/bin/cco" build "$spelling" >"$tmpdir/out" 2>"$tmpdir/err" || rc=$?
        err=$(cat "$tmpdir/err")
        case "$err" in
            *"Unknown option"*)
                fail "cco build must accept '$spelling' (§PB-5 row 3 lists it as the opt-out); got:"$'\n'"$err"; return 1 ;;
        esac
        [[ "$rc" -eq 0 ]] \
            || fail "cco build $spelling must not change the build's outcome, got rc=$rc:"$'\n'"$err" || return 1
        grep -qFe "MOCK_DOCKER_BUILD_INVOKED" "$tmpdir/err" \
            || fail "cco build $spelling must still build; docker was never asked:"$'\n'"$err" || return 1
    done

    # Discrimination: the parser must still REFUSE what it does not know. Without
    # this, a parser mutated to swallow every unrecognised flag passes the loop
    # above while silently accepting typos as options.
    rc=0
    bash "$REPO_ROOT/bin/cco" build --not-a-real-flag >/dev/null 2>"$tmpdir/err" || rc=$?
    [[ "$rc" -ne 0 ]] \
        || fail "the parser no longer refuses an unknown option, so 'it accepts --yes' measures nothing" || return 1
    grep -qFe "Unknown option" "$tmpdir/err" \
        || fail "an unknown option must still be named as such, got:"$'\n'"$(cat "$tmpdir/err")" || return 1
    return 0
}
