#!/usr/bin/env bash
# lib/utils.sh — General utility functions
#
# Provides: expand_path(), _path_exists(), _peel_tab(), check_docker(),
#           check_image(), check_global(), _check_reserved_project_name(),
#           _sed_i(), _sed_i_or_append(), _substitute(), _cco_have_tty(),
#           _cco_warn_gate() (the start-time pause's PROMPT — ADR-0059 + A2; its
#           renderer and buffer live in colors.sh), _cco_version() (the single
#           producer of the CLI's own version — §ID-1)
# Dependencies: colors.sh
# Globals: IMAGE_NAME
#
# ⚠ A `warn` or `note` emitted from THIS file is grouped under the area `session`
# at the start-time pause. The gate derives the area from BASH_SOURCE, so the label
# follows the file, not the subject — see the constraint recorded on that row in
# `_cco_warn_area` (lib/colors.sh) before adding a message here that is about
# something else.

# Expand ~ in paths
expand_path() {
    local path="$1"
    if [[ "$path" == ~* ]]; then
        path="${HOME}${path#\~}"
    fi
    echo "$path"
}

# Strip ONE pair of matched surrounding quotes ('…' or "…") from a value — what
# the shell would have removed from a pasted quoted token (ADR-0050 D8). Not full
# shell dequoting: inner or unbalanced quotes are left literal, so path characters
# survive intact. A no-op on unquoted input. Usage: _strip_surrounding_quotes <s>
_strip_surrounding_quotes() {
    local s="$1"
    [[ ${#s} -ge 2 ]] || { printf '%s' "$s"; return 0; }
    case "$s" in
        \"*\"|\'*\') s="${s:1:${#s}-2}" ;;
    esac
    printf '%s' "$s"
}

# The SINGLE producer of "which cco is this" (design: environment/design/
# session-execution-identity.md §ID-1). Source of truth = package.json `version` at
# the package root (ADR-0037 D7) — no hardcoded string to drift.
#
# Prints the BARE version, or NOTHING when it cannot be read (no jq, no
# package.json). Rendering an unknowable version is deliberately left to the
# caller, because the three callers legitimately say it differently: `cco --version`
# names the root it looked under, `cco whoami` prints the literal `unknown`, and the
# running-registry marker writes an empty field. An invented or defaulted value
# would be read as an answer by all three.
#
# Why one implementation: `cco --version`, `cco whoami`'s host block and the session
# marker each grew their own copy of this jq call, which is how they came to answer
# the same question three different ways.
# Usage: _cco_version   (reads $REPO_ROOT)
_cco_version() {
    local pkg="${REPO_ROOT:-}/package.json"
    [[ -f "$pkg" ]] || return 0
    command -v jq >/dev/null 2>&1 || return 0
    jq -r '.version // empty' "$pkg" 2>/dev/null || true
}

# Check if a path exists as either a file or a directory.
# Canonical check for project.yml sources — repos are directories,
# but extra_mounts can legitimately be single files (e.g. a .docx).
# Using `-d` alone (as pre-runtime-invariants code did) produced false
# negatives for file mounts. Always expand ~ before checking.
# Usage: _path_exists <path>
_path_exists() {
    local path
    path=$(expand_path "$1")
    [[ -e "$path" ]]
}

# True (0) when an interactive controlling terminal is reachable. Use this — NOT
# `[[ -t 0 ]]` — to gate interactive prompts. Resolve/start drive their prompts
# from `while read … done < <(yml_…)` loops, where fd 0 IS the process-
# substitution pipe, so `[[ -t 0 ]]` is ALWAYS false inside them even on a real
# terminal (this silently broke `cco resolve`, which then never prompted). The
# prompts themselves read from /dev/tty, so /dev/tty reachability is the correct
# interactivity test. The subshell keeps the probe from consuming the parent fd 0.
#
# CCO_NONINTERACTIVE=1 forces this to FALSE: "behave as if no terminal existed",
# i.e. take the same non-interactive default branch CI and Docker already take.
# It is the single opt-out every prompt in the codebase honours, and it is what
# `bin/test` exports so the suite cannot block on a prompt. Complementary to (not
# the same as) CCO_ASSUME_YES, which ANSWERS a prompt "yes" rather than skipping it.
#
# Why it is needed: a prompt writes to stdout/stderr, and a caller that CAPTURES
# those (`out=$(cmd 2>&1)` — the test runner, any `$()` wrapper) makes the prompt
# text INVISIBLE while the read still blocks on /dev/tty. The result is a silent,
# unattributable hang. That is exactly how `cco init`'s repo-name prompt froze the
# whole suite whenever it was run from a real terminal instead of CI.
_cco_have_tty() {
    [[ -n "${CCO_NONINTERACTIVE:-}" ]] && return 1
    (exec < /dev/tty) 2>/dev/null
}

# ── The start-time pause (ADR-0059 D1/D10/D11, A2 D20/D21/D23) ───────
#
# `cco start` emits messages and then hands the terminal to `docker compose run`;
# the Claude Code TUI opens over them and the scrollback is gone, so the entire
# message surface of the command was WRITE-ONLY. That is measured, not supposed:
# FI-54 sat in that stream, on the first line after the start command, through a
# complete six-check acceptance run, read by nobody.
#
# ⚠ THE PAUSE IS A PROPERTY OF THE RUN, NOT OF THE WARNING LEVEL (A2 D20). D1 keyed
# it on `warn`, which fused two independent questions: *how serious is this message*
# (the level's job) and *may the user read what this run printed at all* (the
# pause's). A start takes under five seconds; everything cco wrote — `⚠`, `note:`,
# `ℹ`, `✓` alike — is gone before it can be read. So on an interactive terminal the
# launch ALWAYS stops here and waits. What the level changes is what the pause SAYS:
#
#   warnings present    → the grouped list, then `Start the session anyway? [S/a]`
#   notes only          → the grouped notes, then `Press Enter to start`
#   chronicle only      → nothing extra, then `Press Enter to start`
#
# Do not "optimise" the clean case back into an immediate launch: that is what made
# `note()` and `info()` write-only, and a level whose messages cannot be read is not
# a level — the next author facing that reaches for `warn`, which is the failure D3
# exists to prevent.
#
# ONE implementation for BOTH launch paths (`cco start` and `cco new`, D9). Two
# copies is how the twin verb keeps the defect after the fix ships.
#
# It lives HERE, beside `_cco_have_tty`, because that predicate is the whole of
# D11 and the repo enforces a single spelling of it
# (`test_invariant_tty_gate_single_spelling`). No terminal — CI, Docker, a caller
# capturing the output, `CCO_NONINTERACTIVE=1` — means no prompt and a launch that
# proceeds exactly as before: a question whose text a capture swallowed still
# blocks on /dev/tty, and that is a silent unattributable hang.
#
# `CCO_ASSUME_YES=1` (and its flag, `--yes`) is the OTHER opt-out, and the two are
# not interchangeable (A2 D23): `CCO_NONINTERACTIVE` says *there is nobody there*,
# `CCO_ASSUME_YES` says *somebody is there and has already answered*. The second
# still renders the list — automation driven from a real terminal has a reader.
#
# ⚠ THE PROMPT IS PARAMETERISED, THE MECHANISM IS NOT (ADR-0059 A3, from this
# design's §PB-1). `cco build` reaches this same gate — it is the ONE verb that
# rewrites the shared tag, and until now it had no pause mechanism at all — but it is
# not starting a session, so it may not ask "Start the session anyway?". It passes its
# own two strings; every other property of the gate is shared, because INV-WG2/WG3
# forbid a second emitter and a second gate would need its own duplicate
# tty/`CCO_ASSUME_YES` contract to drift from.
#
# 🔴 An EMPTY clean prompt means "do not pause a clean run at all", and that is
# `cco build`'s second difference: D20's always-pause does NOT transfer to it. D20's
# rationale is the TUI HANDOVER — everything cco printed is gone the moment Claude
# Code opens. `cco build` hands the terminal to `docker build`, whose output the user
# can scroll, so the pause is D1's rule (a `warn` gates) and not D20's property of the
# run. Copying D20 here would put a prompt on every clean build in this repo's own CI.
#
# D10: bare Enter STARTS (`[S/a]`); only `a`/`A` aborts, in ALL THREE forms — the
# affordance is uniform even where the clean form does not advertise it, because a
# user who picked the wrong project must be able to back out of the one they did
# pick. Confiscating a session the user explicitly asked for, on a stray keystroke,
# is the worse of the two errors — which is also why an unrecognised answer starts
# rather than re-asking.
#
# The renderer lives in colors.sh beside the buffer (`_cco_warn_gate_render`), NOT
# here: `die`/`refuse`/`_cco_exit` must flush too, and they are defined there. Only
# the PROMPT is here, where `_cco_have_tty` is.
#
# Usage: _cco_warn_gate [<warn-prompt>] [<clean-prompt>]
#   both default to `cco start`'s wording; an EMPTY <clean-prompt> (passed
#   explicitly, not omitted) means a run with no warning is not paused at all.
# Exit: 0 = proceed with the launch, 1 = the user aborted.
_cco_warn_gate() {
    # `${2-…}` and not `${2:-…}`: an explicitly EMPTY second argument is the
    # "no pause on a clean run" request, and `:-` would silently replace it with
    # the default — putting a prompt on every clean `cco build`.
    local warn_prompt="${1:-  Start the session anyway? [S/a]: }"
    local clean_prompt="${2-  → Press Enter to start the session. }"

    # D11 — with no terminal the pause prints NOTHING and returns: the messages are
    # not lost, `_cco_warn_capture_end` flushes them in the same view, without a
    # question nobody could answer.
    _cco_have_tty || return 0

    # BOTH counts are read BEFORE the flush: flushing EMPTIES the buffer (D18), so
    # asking afterwards would report a clean run every time and the `[S/a]` form
    # would never be reached.
    local nwarn nall
    nwarn=$(_cco_warn_capture_count warn)
    nall=$(_cco_warn_capture_count)

    # A caller with no clean-run question has nothing to do on a clean run — and
    # must not FLUSH either: flushing here would print the caller's notes at a
    # moment it did not choose, and then a nested caller's buffer would be empty
    # when its own gate finally rendered.
    # Spelled as an `if` for the same reason D23's branch below is — see its
    # comment: in a function whose return value IS the abort decision, a
    # `[[ … ]] && return` leaves the list non-zero whenever the test is false.
    if [[ "$nwarn" -eq 0 && -z "$clean_prompt" ]]; then
        return 0
    fi

    _cco_warn_flush
    # The renderer supplies its own blank line; a run with nothing captured has to
    # get one here, or the prompt lands glued to the last `ℹ` of the chronicle.
    [[ "$nall" -gt 0 ]] || echo "" >&2

    # D23 — rendered, not asked. Spelled as an `if`, not `[[ … ]] && return`: the
    # short form leaves the whole list non-zero when the test is false, which is a
    # trap to walk into for a function whose return value IS the abort decision.
    if [[ -n "${CCO_ASSUME_YES:-}" ]]; then
        return 0
    fi

    # `%s`, never the string as a format: an image name reaching a format string
    # would be read for `%` escapes.
    local reply
    if [[ "$nwarn" -gt 0 ]]; then
        printf '%s' "$warn_prompt" >&2
    else
        printf '%s' "$clean_prompt" >&2
    fi
    read -r reply < /dev/tty
    case "$reply" in
        [Aa]) echo "" >&2; return 1 ;;
        *)    return 0 ;;
    esac
}

# Emit one docker-compose short-syntax bind-mount line, YAML-DOUBLE-QUOTED so a
# host path containing a space or a YAML-special char (e.g. a folder like
# `Cave gif`, or a leading `@`/`#`) cannot break `docker compose` parsing
# ('found character that cannot start any token'). Compose's own ':' volume
# splitting and `${VAR}` interpolation still apply to the quoted value (both run
# after YAML parsing). $1=host source, $2=container target, $3=mode (ro|rw|"").
# (Paths containing a literal '"' are not supported — not a real bind-mount case.)
_compose_vol() {
    local src="$1" tgt="$2" mode="${3:-}"
    if [[ -n "$mode" ]]; then
        printf '      - "%s:%s:%s"\n' "$src" "$tgt" "$mode"
    else
        printf '      - "%s:%s"\n' "$src" "$tgt"
    fi
}

# Parse a CLI --mount spec into an "<abs_source>\t<target>\t<ro>" line — the
# leading three fields of the record _effective_extra_mounts emits, which
# additionally carries <config_access_policy> and <role> (a reference mount is
# never a config tree, so neither applies here). Compose-gen consumes the two in
# separate loops. Spec: "src[:target][:ro|:rw]".
#   - Read-only is the DEFAULT (ADR-0027 D2 — the common reference-mount case);
#     a trailing ":rw" opts into writable.
#   - target defaults to /workspace/<basename src>.
#   - src is expanded (~) and made absolute against $PWD for a truthful bind.
# Dies on an empty or non-existent source. Usage: _parse_user_mount_spec <spec>
_parse_user_mount_spec() {
    local spec="$1"
    local mode="ro" src target
    case "$spec" in
        *:ro) mode="ro"; spec="${spec%:ro}" ;;
        *:rw) mode="rw"; spec="${spec%:rw}" ;;
    esac
    src="${spec%%:*}"
    if [[ "$spec" == *:* ]]; then target="${spec#*:}"; else target=""; fi
    [[ -z "$src" ]] && die "Invalid --mount spec (empty source): $1"
    src=$(expand_path "$src")
    [[ "$src" != /* ]] && src="$PWD/$src"
    _path_exists "$src" || die "--mount source does not exist: $src"
    [[ -z "$target" ]] && target="/workspace/$(basename "$src")"
    local ro="true"; [[ "$mode" == "rw" ]] && ro="false"
    printf '%s\t%s\t%s\n' "$src" "$target" "$ro"
}

# Split a TAB-separated record into the named variables, one field each.
# This centralizes the "peel by hand" idiom repeated across the coordinate
# readers (resolve / project-validate / project-coords): it MUST be a manual
# peel, never `IFS=$'\t' read`, because tab is whitespace to `read`, which
# collapses adjacent delimiters and so silently drops empty MIDDLE fields —
# exactly the fields the coordinate emitters (yaml.sh *_coords) can produce
# (e.g. a repo with a name but no url → "name\t\tref"). Here each named var
# receives exactly one field, empty fields are preserved, trailing fields
# beyond the last named var are ignored, and missing fields yield empty vars.
# Usage: _peel_tab <record> <var1> [<var2> ...]
_peel_tab() {
    local _rec="$1"; shift
    local _name
    for _name in "$@"; do
        if [[ "$_rec" == *$'\t'* ]]; then
            printf -v "$_name" '%s' "${_rec%%$'\t'*}"
            _rec="${_rec#*$'\t'}"
        else
            printf -v "$_name" '%s' "$_rec"
            _rec=""
        fi
    done
}

# Fit <str> into exactly <width> display columns for a table column: pad short
# strings with trailing spaces, truncate long ones to <width>-1 chars + a
# 1-column ellipsis ("…"). Inputs are ASCII (validated names/tags), so character
# count == display width. We pad manually (not via printf '%-Ns') because the
# ellipsis is multi-byte: printf would pad by bytes and shift the next column.
# Print the result with a plain '%s' and join columns with single spaces.
# Usage: _fit_col <str> <width>
_fit_col() {
    local _s="$1" _w="$2" _n
    _n=${#_s}
    if (( _n > _w )); then
        printf '%s…' "${_s:0:$((_w - 1))}"   # truncated → exactly <width> columns
        return 0
    fi
    printf '%s%*s' "$_s" "$((_w - _n))" ''
}

# Check Docker is running
check_docker() {
    if ! docker info >/dev/null 2>&1; then
        die "Docker daemon is not running. Start Docker Desktop."
    fi
}

# ── Session-identity detection (R1) ──────────────────────────────────
# `cco start` launches with `docker compose run --rm`, which IGNORES the compose
# `container_name: cc-<project>` and assigns an opaque `<project>-claude-run-<hash>`
# name — so grepping `docker ps` names for `^cc-<name>$` NEVER matches a live
# session. The compose declares `labels: cco.project: "<project>"` (cmd-start.sh)
# which IS honored under `run`; the label is the session-identity contract, the
# container name is cosmetic. All session detection goes through these helpers.

# _cco_session_running <project-name> → 0 if a running session for the project.
# Thin boolean wrapper over the tri-state _cco_session_status (single source): host
# → docker-authoritative; in-container → registry (a `unknown` is not `running`). Used
# by the host-side `cco start` guard, where the host branch is always definitive.
_cco_session_running() {
    [[ "$(_cco_session_status "$1")" == running ]]
}

# _cco_session_container_ids <project-name> → running container IDs (newline list).
_cco_session_container_ids() {
    docker ps --filter "label=cco.project=$1" --format '{{.ID}}' 2>/dev/null
}

# _cco_any_session_containers → "ID<TAB>project" for every running cco session
# (any project), via the label-key existence filter. Empty when none run.
_cco_any_session_containers() {
    docker ps --filter "label=cco.project" \
        --format '{{.ID}}	{{.Label "cco.project"}}' 2>/dev/null
}

# ── Session running registry (ADR-0045, refined by ADR-0047) ─────────
# A host-maintained set of markers — one file per running session, keyed by the
# cco.project label (R1) — under STATE (<state>/cco/running/). Its reason to exist:
# in-container, `docker ps` is scoped by the cco-docker-proxy to the session's OWN
# container (or absent when mount_socket:false), so every OTHER project reads as a
# false `stopped`. The registry supplies that truth where docker cannot.
#
# Confidentiality (ADR-0047 reconciliation): marker filenames ARE project names, the
# S1-class confidential data. So the dir is NOT a claude-readable :ro mount (that
# would let `ls` enumerate every project, re-opening the leak ADR-0047 closed);
# instead it mounts :ro UNDER the cco-svc privileged root
# (/var/lib/cco-internal/state/cco/running). In-container it is read ONLY inside the
# already-elevated `cco __store list/show` (cco-svc can traverse the boundary), with
# cross-project visibility gated by the existing _env_in_scope row-scoping. The claude
# user cannot traverse the 0700 root, so no raw enumeration.
#
# Writers are HOST-SIDE ONLY (cco start/stop). docker stays the host source of truth;
# the registry is a reconciled cache. _cco_session_status is the consumer.
_cco_running_dir() {
    printf '%s\n' "$(_cco_state_dir)/running"
}

# The reserved internal built-in session names (ADR-0027): framework-provided
# sessions launched by name (`cco start config-editor|tutorial`), NOT indexed
# projects — so `cco list` (which enumerates the index) never showed them. R3
# surfaces them as KIND 'builtin' via their fixed, non-secret names (no registry
# enumeration needed — status is probed per name, honoring the ADR-0047 boundary).
# Newline-separated, in display order.
_cco_internal_builtins() { printf 'config-editor\ntutorial\n'; }

# Host-only. Create/refresh the marker for a running session (label = cco.project).
# Reconciliation keys off the FILENAME vs docker ps, so a container id (unknown before
# the blocking `run`) is still never needed here.
#
# ID-1 (design: environment/design/session-execution-identity.md §ID-1, ADR-0045
# amendment): the body is the RECORD OF LAUNCHER IDENTITY — which cco started this
# session, installed how, from where. It answers a question nothing else could: the
# CLI that launches a session and the cco baked into the image it runs are separate
# artefacts and diverge constantly.
#
# `version=` used to be written from ${CCO_VERSION:-}, a variable assigned NOWHERE in
# the repository, so the field had always been empty — the slot existed and never held
# anything. It is now sourced from the single producer.
#
# `repo_root=` is a HOST path and stays here deliberately: this file lives behind the
# ADR-0047 privilege boundary, readable in-session only through the elevated
# `cco __store`. It is the one thing the container environment must NEVER carry
# (ADR-0059 D6) — see §ID-2.
_cco_running_mark() {
    local label="$1" dir
    [[ -z "$label" ]] && return 0
    dir=$(_cco_running_dir)
    mkdir -p "$dir" 2>/dev/null || return 0
    printf 'started_at=%s\nversion=%s\nprovenance=%s\nrepo_root=%s\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null)" \
        "$(_cco_version)" \
        "$(_cco_install_provenance)" \
        "${REPO_ROOT:-}" \
        > "$dir/$label" 2>/dev/null || true
}

# Host-only. Remove a session marker (idempotent).
_cco_running_unmark() {
    local label="$1"
    [[ -z "$label" ]] && return 0
    rm -f "$(_cco_running_dir)/$label" 2>/dev/null || true
}

# Host-only liveness reconciliation (ADR-0045): prune markers with no live container.
# The PRIMARY reaper for the common no-`cco stop` exit is cco start's own post-run
# unmark; this sweep is the backstop for unclean exits (Ctrl-C mid-abort, docker kill,
# host reboot). No-op in-container (no full docker) and when docker is unavailable.
_cco_running_reconcile() {
    _cco_in_container && return 0
    command -v docker >/dev/null 2>&1 || return 0
    local dir; dir=$(_cco_running_dir)
    [[ -d "$dir" ]] || return 0
    local f label
    for f in "$dir"/*; do
        [[ -e "$f" ]] || continue           # empty dir → literal glob, skip
        label=$(basename "$f")
        [[ -z "$(docker ps --filter "label=cco.project=$label" --format '{{.ID}}' 2>/dev/null)" ]] \
            && rm -f "$f" 2>/dev/null || true
    done
}

# Tri-state session status (B4). host → docker (authoritative, never unknown);
# in-container → the registry marker (unknown when the registry is absent/unreadable,
# NEVER a false `stopped` — the proxy-scoped in-container docker channel is not
# consulted). Prints one of: running | stopped | unknown.
_cco_session_status() {
    local label="$1"
    if _cco_in_container; then
        local dir; dir=$(_cco_running_dir)
        # Registry absent/unreadable (e.g. cco_access=none → no internal mount) → unknown.
        [[ -d "$dir" ]] || { printf 'unknown\n'; return 0; }
        if [[ -e "$dir/$label" ]]; then printf 'running\n'; else printf 'stopped\n'; fi
        return 0
    fi
    if [[ -n "$(docker ps --filter "label=cco.project=$label" --format '{{.ID}}' 2>/dev/null)" ]]; then
        printf 'running\n'
    else
        printf 'stopped\n'
    fi
}

# Colored display token for a session status (B4). One place so `cco list`,
# `cco list project`, and `cco project show` render the tri-state identically —
# unknown (YELLOW) is surfaced honestly rather than collapsed to `stopped`.
_cco_session_status_display() {
    case "$(_cco_session_status "$1")" in
        running) printf '%b' "${GREEN}running${NC}" ;;
        unknown) printf '%b' "${YELLOW}unknown${NC}" ;;
        *)       printf 'stopped' ;;
    esac
}

# Check image exists.
#
# Under dev mode $IMAGE_NAME is ALREADY the mapped `…-dev` name (bin/cco's dev block
# maps it once, at engage). So the miss must name BOTH images — the dev one that is
# absent and the real one it is the twin of — or the reader reaches for the published
# image, which is the one thing this mode exists to keep them away from.
#
# 🔴 There is deliberately NO fallback to the unmapped image (ADR-0060 D3): falling
# back would run PUBLISHED code in a dev session, which is the original incident with
# a warning on top. The only way out is to build the dev image.
check_image() {
    docker image inspect "$IMAGE_NAME" >/dev/null 2>&1 && return 0
    if _cco_dev_active; then
        # Set by bin/cco at the moment it maps, so it is empty exactly when nothing
        # was mapped (an explicit CCO_IMAGE_NAME) — where there is no second name to
        # honestly report.
        local base="${_CCO_DEV_IMAGE_BASE:-}"
        die "Dev image '$IMAGE_NAME' not found${base:+ (the dev twin of '$base')}. Run 'cco --dev build' to build it. cco will not fall back${base:+ to '$base'} — that would run published code in a dev session."
    fi
    die "Docker image '$IMAGE_NAME' not found. Run 'cco build' first."
}

# ═══════════════════════════════════════════════════════════════════════
# Image identity, and the CLI↔image divergence classifier (§LS)
#
# Design: docs/maintainers/environment/design/session-execution-identity.md §ID-4,
# §LS-1..LS-4. Three consumers read this: the launch boundary (`cco start`,
# `cco new`), the production boundary (`cco build`, for the ref the tag holds NOW),
# and — through them — nothing else. Building it once is what stops the same rule
# being specified twice and drifting.
#
# 🔴 The one rule the whole section turns on: **`unknown` is never equal to
# anything, including itself.** `_cco_build_ref` is fail-safe and returns the
# literal string `unknown` when it cannot answer; a naive string compare would read
# `unknown == unknown` as AGREEMENT and pass a session that runs a completely
# foreign image. A policy that reads a missing answer as agreement is a false
# success, which is the one failure this design is not permitted to have.
# ═══════════════════════════════════════════════════════════════════════

# Read BOTH identity labels of <image> in ONE `docker image inspect`.
# Prints a single record: "<cco.build-ref>\t<cco.version>\t<read-state>".
# Either label field is EMPTY when the image does not carry that label.
#
# <read-state> is `ok` or `unreadable`, and it exists because the two shapes are
# NOT the same fact even though they produce the same empty fields: an image that
# is not on this machine (reachable exactly because LS-2 keys on the RESOLVED
# `docker.image`, which a project may pin to something never built here) carries
# no answer because nothing was read, while an image whose Labels map simply lacks
# the key carries no answer because nothing was written. Both are `unknown`; only
# the REASON differs, and a reason that misdescribes what was observed sends the
# reader looking in the wrong place.
#
# 🔴 NEVER `docker run` (LS-1). Inside a cco session `docker run` returns rc 0 with
# EMPTY stdout — only the exit code crosses the proxy (FI-82) — and without
# `--entrypoint` it does not replace the ENTRYPOINT either: it launches Claude Code
# and LOOKS successful. A reader built on it would hand the classifier an empty
# string with a success status, which is exactly the input that must never be read
# as agreement. `docker image inspect` returns real output from both the host and a
# session, which is why the identity lives in a LABEL at all.
#
# ALWAYS returns 0, and reports the failure in the RECORD rather than in the exit
# status: the caller's question is "what does the image say about itself", and
# "nothing" is an answer the classifier is built to receive. A non-zero here would
# make an unreadable image an ERROR — and worse, every caller reads this through
# `x=$(…)`, where under `set -e` a non-zero substitution aborts the verb.
_cco_image_identity() {
    local image="${1:-}" out="" ref="" ver="" state="ok"
    if [[ -z "$image" ]] || ! command -v docker >/dev/null 2>&1; then
        state="unreadable"
    else
        # ONE call, both labels, tab-separated. A missing key on a present Labels
        # map renders empty; a NIL Labels map (every image built before ID-4
        # landed) makes Go's `index` fail the template, so docker exits non-zero
        # with nothing on stdout — both shapes must arrive here as "no answer".
        out=$(docker image inspect "$image" \
                  --format '{{index .Config.Labels "cco.build-ref"}}'$'\t''{{index .Config.Labels "cco.version"}}' \
                  2>/dev/null) || { out=""; state="unreadable"; }
    fi
    out=${out%%$'\n'*}
    ref=${out%%$'\t'*}
    case "$out" in *$'\t'*) ver=${out#*$'\t'} ;; *) ver="" ;; esac
    # `<no value>` is what a Go template prints for a lookup it could not resolve.
    # It is not an identity; normalise it to the same "no answer" the empty string
    # already carries, so exactly one shape reaches the classifier.
    [[ "$ref" == "<no value>" ]] && ref=""
    [[ "$ver" == "<no value>" ]] && ver=""
    printf '%s\t%s\t%s\n' "$ref" "$ver" "$state"
}

# The paths whose change makes a rebuild owed: every prefix the `Dockerfile`
# COPYs into the image, plus the `Dockerfile` itself (a change to the recipe
# changes the image without any COPYed path moving).
#
# Declared ONCE, here, and kept honest by a static lint in tests/test_invariants.sh
# (LS-4c): every source argument of every `COPY` must be covered by a prefix below,
# and every prefix below must be used by some `COPY`. Without the lint this list is
# a hand-kept copy of the Dockerfile that goes stale the first time a COPY is added
# — and it would go stale SILENTLY, because a narrower list can only suppress a
# message, never produce a wrong one.
#
# ⚠ The classifier is a LOWER BOUND ON SILENCE, never on reporting: a path that
# matches nothing here is treated as BAKING and therefore reported. Unmatched ⇒
# bakes ⇒ report. That direction is deliberate — a false alarm costs a keystroke, a
# missed one runs the wrong orchestrator for a whole session.
#
# What it cannot see, and does not pretend to (design Appendix C): uncommitted
# working-tree changes (docker builds the TREE while the label names a COMMIT, so
# the label is a lower bound on identity); build-args (CLAUDE_CODE_VERSION,
# MCP_PACKAGES, SETUP_BUILD_SCRIPT_CONTENT); network content (`npm install -g
# …@latest`). `.dockerignore` is deliberately NOT the oracle — its `*.md` pattern
# does not cross `/`, so reading it as a path list is the resolver trap itself.
_cco_baked_paths() {
    printf '%s\n' \
        'proxy/' \
        'config/' \
        'bin/' \
        'lib/' \
        'templates/' \
        'docs/users/' \
        'defaults/managed/' \
        'changelog.yml' \
        'package.json' \
        'Dockerfile'
}

# True (0) when <path> enters the image. Prefix match on the declared set, with
# `Dockerfile`-style exact entries covered by the same comparison.
# Usage: _cco_path_bakes <repo-relative-path>
_cco_path_bakes() {
    local p="${1:-}" pre
    [[ -n "$p" ]] || return 1
    while IFS= read -r pre; do
        [[ -n "$pre" ]] || continue
        pre="${pre%/}"
        [[ "$p" == "$pre" || "$p" == "$pre"/* ]] && return 0
    done < <(_cco_baked_paths)
    return 1
}

# Classify this CLI against <image>. Prints ONE tab-separated record:
#
#   <class>\t<tier>\t<a>\t<b>\t<c>
#
#   class ∈ agree | diverge | unknown          tier ∈ developer | enduser
#   agree             — a,b,c empty
#   unknown           — a = the reason, in the shape M4 renders after the colon
#   diverge developer — a = the image's build ref, b = how many baked paths
#                       changed, c = the first of them
#   diverge enduser   — a = the image's cco version, b = this CLI's version
#
# The class alone is the design's stated return value; the rest of the record is
# what the MESSAGE needs, carried out of the one place that computed it rather
# than recomputed by each caller from a second reading of the same facts.
#
# Which oracle applies is decided by `_cco_install_provenance`, and `unknown`
# provenance fails SAFE to the end-user tier: an installation cco cannot classify
# is not one to hand the developer's silent-on-docs treatment to.
#   developer (clone, worktree included) → cco.build-ref + a path-class diff.
#     A ref comparison would be WRONG here and measurably so: on the tree this
#     design was written on, HEAD was 8 commits past the image's label and every
#     one of those commits touched documentation only. Nothing was owed and a ref
#     comparison would have said otherwise — which is how a gate trains the
#     operator to ignore it.
#   end user (npm, brew, unknown) → cco.version. `_cco_build_ref` is structurally
#     uncomputable there: an npm REPO_ROOT has no `.git`.
#
# Usage: _cco_divergence_class <image>
_cco_divergence_class() {
    local image="${1:-}"
    local ident ref ver state prov
    ident=$(_cco_image_identity "$image")
    # `_peel_tab`, never `IFS=$'\t' read`: tab is WHITESPACE to `read`, which
    # collapses adjacent delimiters and silently drops empty MIDDLE fields — and an
    # image with a build ref but no version label emits exactly that record
    # ("<ref>\t\tok"), so `read` would hand `ok` to $ver and leave $state empty.
    _peel_tab "$ident" ref ver state
    prov=$(_cco_install_provenance)

    # Which oracle applies. `unknown` provenance fails SAFE to the end-user tier:
    # an installation cco cannot classify is not one to hand the developer's
    # silent-on-docs treatment to.
    local tier=enduser
    [[ "$prov" == "clone" ]] && tier=developer

    # The read failed outright, so NEITHER oracle has anything to say and the tier
    # does not change the answer. Reported before the tiers split, so the two
    # cannot drift into two spellings of one fact.
    if [[ "$state" == "unreadable" ]]; then
        # §6.1 row 3, verbatim. It names the image again even though M4's frame
        # already did: §6 is the contract, and a reason paraphrased at the call
        # site is a reason no test can pin.
        printf 'unknown\t%s\t'"'"'%s'"'"' could not be read (docker image inspect failed)\t\t\n' \
            "$tier" "$image"
        return 0
    fi

    # `unknown` in a LABEL is not an identity — it is this design's own marker for
    # "the cco that built me could not answer". Collapse it into the same "no
    # answer" an absent label carries, but remember WHICH it was: the two produce
    # different M4 reasons, and a reason that misdescribes what was observed is
    # worse than none.
    local ref_state="ok" ver_state="ok"
    [[ -z "$ref" ]] && ref_state="absent"
    [[ "$ref" == "unknown" ]] && ref_state="unknown"
    [[ -z "$ver" ]] && ver_state="absent"
    [[ "$ver" == "unknown" ]] && ver_state="unknown"

    if [[ "$tier" == "developer" ]]; then
        # ── Developer tier ───────────────────────────────────────────
        case "$ref_state" in
            absent)  printf 'unknown\tdeveloper\tthe image carries no cco.build-ref label\t\t\n'; return 0 ;;
            unknown) printf 'unknown\tdeveloper\tthe image'"'"'s cco.build-ref label is '"'"'unknown'"'"'\t\t\n'; return 0 ;;
        esac
        # THE equality this rule exists to forbid: our own ref may also be the
        # literal `unknown` (a worktree whose gitdir has gone, git absent from
        # PATH). Comparing the two would call a foreign image a match.
        local mine; mine=$(_cco_build_ref)
        if [[ -z "$mine" || "$mine" == "unknown" ]]; then
            printf 'unknown\tdeveloper\tthis cco cannot resolve its own build ref\t\t\n'; return 0
        fi
        local sha="$ref"
        case "$ref" in *@*) sha=${ref##*@} ;; esac
        if ! git -C "$REPO_ROOT" cat-file -e "${sha}^{commit}" >/dev/null 2>&1; then
            printf 'unknown\tdeveloper\tcommit %s is not in this repository (rebased, or a shallow clone)\t\t\n' "$sha"
            return 0
        fi
        # The staleness predicate: a PATH-CLASS diff, not a ref comparison.
        local n=0 first="" path
        while IFS= read -r path; do
            [[ -n "$path" ]] || continue
            _cco_path_bakes "$path" || continue
            n=$((n + 1))
            [[ -n "$first" ]] || first="$path"
        done < <(git -C "$REPO_ROOT" diff --name-only "${sha}..HEAD" 2>/dev/null)
        if [[ "$n" -eq 0 ]]; then
            printf 'agree\tdeveloper\t\t\t\n'
        else
            printf 'diverge\tdeveloper\t%s\t%s\t%s\n' "$ref" "$n" "$first"
        fi
        return 0
    fi

    # ── End-user tier (npm, brew, and `unknown` provenance, fail-safe) ──
    case "$ver_state" in
        absent)  printf 'unknown\tenduser\tthe image carries no cco.version label\t\t\n'; return 0 ;;
        unknown) printf 'unknown\tenduser\tthe image'"'"'s cco.version label is '"'"'unknown'"'"'\t\t\n'; return 0 ;;
    esac
    local cli; cli=$(_cco_version)
    # Symmetric with the developer tier's own-ref check, and load-bearing for the
    # opposite reason: here an unresolvable own-version would make `"" != "0.7.0"`
    # true and produce a `die` — a false FAILURE, where the label case produces a
    # false success. LS-5's last row rules both: unresolvable ⇒ warn, never a die
    # and never silence.
    if [[ -z "$cli" || "$cli" == "unknown" ]]; then
        printf 'unknown\tenduser\tthis cco cannot resolve its own version\t\t\n'; return 0
    fi
    if [[ "$ver" == "$cli" ]]; then
        printf 'agree\tenduser\t\t\t\n'
    else
        printf 'diverge\tenduser\t%s\t%s\t\n' "$ver" "$cli"
    fi
    return 0
}

# The LAUNCH boundary's single decision (§LS-5, §LS-6, §LS-7), called from BOTH
# `cco start` and `cco new`. One helper, per D9's rule learned by amendment: two
# copies is how the twin verb keeps the defect after the fix ships.
#
# The two-tier remedy is not a preference, it is what the two oracles can support:
#   developer (clone)  → M3, a `warn`. It renders at the ADR-0059 pause and
#                        escalates it, so every named mixed workflow (CT1-CT4) stays
#                        one keystroke away. FI-85's own closure REQUIRED a mixed
#                        CLI × image combination to be runnable, and that
#                        investigation's closure is this design's precondition.
#   end user           → M5, a `die`. Their sessions would otherwise silently run an
#                        orchestrator a release behind, on a machine with no
#                        checkout to inspect. One warn for everyone was rejected
#                        precisely because a NON-INTERACTIVE end-user start would
#                        pass silently — the case that must be blocked.
#   unresolvable       → M4, a `warn`, in BOTH tiers. Never a `die`: blocking every
#                        image built before this landed would be "a system that
#                        stops working". It decays — the first rebuild stamps the
#                        labels — and it names that rebuild as the remedy.
#
# `die` is exit 1, never `refuse`'s exit 2: exit 2 is reserved for the
# access-boundary class (ADR-0043's convention — retry with wider access, or on the
# host), and a divergence refusal is not an access decision.
#
# ⚠ `CCO_ASSUME_YES` is NOT an escape here (LS-6). It ANSWERS A PROMPT; the `die` is
# not a prompt. `--force` is the only escape, and it announces itself as M6 — a
# `note`, so the override is visible in the pause list. A `--force` that said
# nothing would be indistinguishable from a guard that never fired.
#
# Usage: _cco_check_image_divergence <image> <force-remedy> <force> <enforce>
#   <force-remedy>  the command the message names as the way through, spelled as the
#                   CALLER would be re-run (`cco start <project> --force`,
#                   `cco new --force`) — a remedy that is not executable as printed
#                   is not a remedy
#   <force>         true when --force was passed
#   <enforce>       false on the inspection path (`--dry-run`, LS-7): it EVALUATES
#                   and PRINTS, and does not gate. The divergence is precisely what
#                   an inspection is for, so hiding it would be the worse of the two
#                   ways to get D8 wrong — and blocking it would make the inspection
#                   path stricter than the real one.
# Exit: 0, or `die`s (exit 1) on an enforced end-user divergence.
_cco_check_image_divergence() {
    local image="${1:-}" remedy="${2:-}" force="${3:-false}" enforce="${4:-true}"
    [[ -n "$image" ]] || return 0

    local rec class tier a b c
    rec=$(_cco_divergence_class "$image")
    # Same rule as above, for the same reason — and here it is prophylactic rather
    # than corrective: the classifier's empty fields are all TRAILING today, which
    # `read` survives, so a future record with an empty middle field would break
    # this parse silently rather than loudly.
    _peel_tab "$rec" class tier a b c

    case "$class" in
        agree)
            # ⭐ The docs-only case lands here, and the SILENCE is the rule (LS-4a),
            # not an omission: a delta that changes no byte of the image owes no
            # rebuild, and a gate that fires after every commit is one the operator
            # learns to answer without reading.
            return 0
            ;;
        diverge) : ;;   # the two tiers below
        *)
            # `unknown`, and ANYTHING ELSE. Spelled as the default arm deliberately:
            # the one outcome that must never be reached by accident is the `die`,
            # so nothing is permitted to fall INTO it. A classifier that somehow
            # answered nothing at all would otherwise arrive at the end-user branch
            # with two empty versions and refuse a launch over a comparison nobody
            # made — the mirror of the `unknown == unknown` false success, and the
            # more expensive one.
            warn "cannot verify that '$image' matches this cco: ${a:-the image identity could not be read}. Run 'cco build' to re-establish the image's identity."
            return 0
            ;;
    esac

    if [[ "$tier" == "developer" ]]; then
        warn "the image '$image' was built from ${a}, and this cco tree has changed ${b} baked path(s) since then (e.g. ${c}). This session runs the image's cco, not your checkout. Run 'cco build' to rebuild it."
        return 0
    fi

    if [[ "$force" == "true" ]]; then
        note "--force: starting on an image built by cco ${a} while this cco is ${b}."
        return 0
    fi

    local msg="the image '$image' was built by cco ${a}, but this cco is ${b}. A session started now would run the older orchestrator inside the container. Run 'cco build' to rebuild the image, or '${remedy}' to start anyway."
    # LS-7: the inspection path reports the same fact and lets the run finish.
    [[ "$enforce" == "true" ]] || { warn "$msg"; return 0; }
    die "$msg"
}

# Check global config exists (created by cco init, or migrated by cco update).
# A legacy user (vault backup present, ~/.cco/.claude not yet populated) must be
# pointed at 'cco update' — the eager global migration — not 'cco init', which would
# seed defaults and force an unexpected overwrite-confirm on the next update (H5).
check_global() {
    # In container-operator mode the store is bind-mounted by `cco start` (possibly
    # narrowed to referenced packs at read-project/edit-project). A missing
    # ~/.cco/.claude is then a host-setup concern, never actionable in-container —
    # degrade instead of the host-only "run cco init" hint (R3). Read verbs
    # (list/show) go on to show what IS in scope + the hidden-by-scope notice;
    # write verbs are already gated by the operator shim before reaching here.
    _cco_container_operator && return 0
    if [[ ! -d "$(_cco_global_claude_dir)" ]]; then
        if _cco_have_backup "$(_cco_state_dir)/backups" 2>/dev/null; then
            die "Global config not found, but a legacy vault backup exists. Run 'cco update' to migrate your global config from the vault."
        fi
        die "Global config not found. Run 'cco init' first."
    fi
}

# Validate a project name's charset. A project name is an IDENTITY (id == name;
# the index/tags/dir keys are the raw name), so we VALIDATE-and-reject, never
# sanitize-and-transform — transforming would desync id from the stored name and
# corrupt every store keyed by it (ADR-0031 D5). The single definition shared by
# `cco init`, `cco start`, and `cco project rename`. The charset is the canonical
# lowercase-hyphen-digit form (Design Invariant 10, matching packs/templates/
# remotes); it excludes uppercase, '_', ':' '/' space and YAML/shell specials
# that would break the index/tags parsers or nest the identity directories.
# Returns 0 when valid. Usage: _cco_valid_project_name <name>
_cco_valid_project_name() {
    [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]]
}

# Reserved project names (used as keywords by CLI commands)
RESERVED_PROJECT_NAMES=("global" "all" "tutorial" "config-editor")

# Check if a project name is reserved
_check_reserved_project_name() {
    local name="$1"
    local reserved
    for reserved in "${RESERVED_PROJECT_NAMES[@]}"; do
        if [[ "$name" == "$reserved" ]]; then
            die "Project name '$name' is reserved. Choose a different name."
        fi
    done
}

# ── Destructive-action confirmation (ADR-0029 D2) ────────────────────
# The uniform contract for every destructive / irreversible action. The CALLER
# prints the preview (what will be removed, incl. any id-keyed cascade) and
# performs any "--force overrides an in-use/overwrite block" check BEFORE calling
# this; the helper owns only the remaining three steps:
#   1. skip == true  → proceed silently (set by -y/--yes, or --force which
#                      implies -y).
#   2. otherwise, on a TTY → ask "<prompt> [y/N]" (default No) and read the reply.
#   3. otherwise (no TTY, no skip) → die with a "re-run with -y" message, so a
#      destructive action is never performed unattended by accident.
# Returns 0 to proceed, non-zero when the user answers No (caller prints an
# "Aborted" line and returns 0). Models cmd_forget's confirm, but DIES (never
# silently skips) when non-interactive — the ADR-0029 D2 maintainer ruling.
# Usage: _confirm_destructive <skip-bool> <prompt>
_confirm_destructive() {
    local skip="$1" prompt="$2" reply
    [[ "$skip" == true ]] && return 0
    if ! _cco_have_tty; then
        die "Refusing to proceed without confirmation ($prompt) — re-run with -y."
    fi
    printf '%s [y/N] ' "$prompt" >&2
    read -r reply < /dev/tty
    [[ "$reply" =~ ^[Yy]$ ]]
}

# ── Portable sed -i ──────────────────────────────────────────────────
# macOS sed requires -i '' while GNU sed requires -i without argument.

# Replace all occurrences of a pattern in a file.
# Usage: _sed_i <file> <pattern> <replacement> [delimiter]
_sed_i() {
    local file="$1" pattern="$2" replacement="$3" delim="${4:-|}"
    sed -i '' "s${delim}${pattern}${delim}${replacement}${delim}g" "$file" 2>/dev/null || \
        sed -i "s${delim}${pattern}${delim}${replacement}${delim}g" "$file"
}

# Replace a key: value field in-place, or append it if missing.
# Usage: _sed_i_or_append <file> <key> <value>
_sed_i_or_append() {
    local file="$1" key="$2" value="$3"
    if grep -q "^${key}:" "$file" 2>/dev/null; then
        _sed_i "$file" "^${key}:.*" "${key}: ${value}"
    else
        printf '%s: %s\n' "$key" "$value" >> "$file"
    fi
}

# Replace a {{PLACEHOLDER}} in a file with a value.
# Uses awk to avoid delimiter conflicts (values may contain / or |).
# Usage: _substitute <file> <placeholder> <value>
_substitute() {
    local file="$1" placeholder="$2" value="$3"
    local token="{{${placeholder}}}"
    # Escape & and \ in value to prevent awk gsub back-reference interpretation
    awk -v tok="$token" -v val="$value" '
        BEGIN { gsub(/\\/, "\\\\", val); gsub(/&/, "\\\\&", val) }
        { gsub(tok, val); print }
    ' "$file" > "$file.tmp" \
        && mv "$file.tmp" "$file"
}

# Run arbitrary sed expression(s) portably (macOS + GNU).
# Usage: _sed_i_raw <file> <sed_args...>
_sed_i_raw() {
    local file="$1"; shift
    sed -i '' "$@" "$file" 2>/dev/null || \
        sed -i "$@" "$file"
}
