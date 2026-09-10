#!/usr/bin/env bash
# tests/test_u2a_divergence.sh — unit U2a: the divergence POLICY at the two
# host-side boundaries, production (`cco build`) and launch (`cco start`/`cco new`).
#
# Contract source: docs/maintainers/environment/design/session-execution-identity.md
#   §5 §PB (production gate) and §LS (launch classifier + two-tier remedy),
#   §6 (the verbatim message table M0…M12),
#   §7 (the per-rule discrimination contract — the rows this file answers).
# Every assertion below is derived from those sections, and none from
# lib/cmd-build.sh, lib/cmd-start.sh, lib/cmd-new.sh or lib/utils.sh: the tests
# were written against the design while the implementation was being written in
# parallel, which is the only arrangement under which "the test agrees with the
# code" carries information (§C2). The Dockerfile is read — but as the ORACLE §LS-4
# names ("the classifier is derived from the Dockerfile, not from a hand-kept
# list"), at run time, by the lint whose whole job is to compare the two.
#
# ── The §7 rows this file measures ───────────────────────────────────
#   ID-4   the image gains `cco.version`; ARG before LABEL, and the build passes
#          the arg with a VALUE (not merely with the key)
#   P0     the announcement survives the arming of the build gate
#   PB-2   a clone-provenance build of the production tag warns once, and the
#          prompt is the `Overwrite '<image>' anyway? [S/a]` form (M1 / M12)
#   PB-2b  `cco --dev build` carries no ownership warn
#   PB-2c  `CCO_IMAGE_NAME=… cco build` carries no ownership warn
#   PB-3   standing in a cco clone while a non-clone cco builds ⇒ M2, naming both trees
#   PB-5a  no tty / CCO_NONINTERACTIVE ⇒ render, build, exit 0
#   PB-5b  answering `a` ⇒ `docker build` is NEVER invoked, exit 0
#   PB-6   a capture armed by a caller survives `cmd_build`
#   LS-1   the identity is read with `docker image inspect`, never `docker run`
#   LS-2   the read keys on the RESOLVED image, not on $IMAGE_NAME
#   LS-3   `unknown` is never agreement — including `unknown` == `unknown`
#   LS-4a  a docs-only delta is SILENT      ⌉ one fixture, one commit apart:
#   LS-4b  a `lib/` delta warns exactly once ⌋ only the changed path differs
#   LS-4c  static lint: `_cco_baked_paths()` covers every `COPY` SOURCE argument
#   LS-5a  end-user tier + version divergence ⇒ exit 1, naming `--force`
#   LS-5b  developer tier + the SAME image  ⇒ exit 0
#   LS-6   `CCO_ASSUME_YES=1` does not swallow the die; `--force` does, and says so
#   LS-2b  `cco new` carries the same outcome as `cco start` — LS-2's second
#          sentence, the shared helper. (Called LS-7 in §7 until 2026-09-09,
#          when the ID collision with §5's `--dry-run` rule was corrected.)
#   LS-7   `--dry-run` evaluates and prints, and does not pause
#   LS-7b  `--dry-run` on the END-USER tier: exit 0, M5's verbatim text as a
#          `warn`, and THE COMPOSE IS STILL PRODUCED (ruled 2026-09-08)
#   LS-3b  the mirror of LS-3's trap — OUR OWN oracle unresolvable ⇒ M4 `warn`
#          and exit 0, on both tiers. A die there is a false FAILURE that fires
#          on every start until the metadata is repaired
#   §6.1   M4's `<reason>` is an OPEN set (ruled 2026-09-08). Every route owes
#          its OWN sentence, asserted on its VALUE and in place: the M4 frame is
#          identical on all five, so "M4 fired" separates none of them
#
# ── What this file deliberately does NOT measure, and why ────────────
#
#   * §CS and §SH. Consumption (`/run/cco/session.env`, the statusline tag, the
#     hold) and the shared-install repair are BAKED — they live in
#     config/entrypoint.sh and config/hooks/. They are unit U2b and U1
#     respectively; tests/test_entrypoint_claude_install.sh owns §SH.
#
#   * ID-1, ID-2, ID-3 and P0's own three-part assertion. They landed with U1 and
#     are measured where they were built: tests/test_start_dry_run.sh
#     (`…_launcher_identity_env_emitted`, `…_never_emits_repo_root`),
#     tests/test_build.sh (`…_announces_image_ref_and_repo_root_before_building`),
#     tests/test_invariants.sh. Re-asserting them here would duplicate a contract,
#     not measure one. What IS measured here is the only thing U2a changes about
#     them: P0's line must survive `cmd_build` arming the warn capture (a captured
#     `info` would vanish, and the announcement is the one line that tells the
#     maintainer WHICH tree is about to be baked).
#
#   * ID-4's sibling, `cco.build-ref`. tests/test_build.sh:220-248 owns the
#     ARG-before-LABEL shape for that label and step 5 extends it; the assertions
#     here are about the NEW field only.
#
#   * That a real `docker build` bakes a non-empty `cco.version`. No suite can:
#     the build is not hermetic. The static ordering assertion is the half a suite
#     CAN pin (the same split test_build.sh already documents for `cco.build-ref`),
#     and the build-arg VALUE assertion is the other half — a key-presence
#     assertion would survive the very mutation it appears to cover, which is
#     exactly how `version=${CCO_VERSION:-}` sat present-and-empty for a release.
#
#   * The `[S/a]` prompt at anything but `cco build`. ADR-0059's own pause is
#     tests/test_warn_capture.sh's subject.
#
# ── Measurement traps this file is written against ───────────────────
#
#   * A PRESENCE assertion survives the mutation it appears to cover. Every
#     identity field here is asserted on its VALUE, computed from the same
#     producer the code calls (`_cco_version`, `_cco_build_ref`) — never a literal.
#
#   * An ABSENCE assertion is a false pass whenever the fixture could not have
#     produced the thing anyway. PB-2b, PB-2c and LS-4a therefore run the SAME
#     invocation twice — once in the shape that must speak and once in the shape
#     that must not — and require the speaking one to speak first. A silent
#     binary fails them both.
#
#   * The suite's ambient warnings would make every gate assertion accidentally
#     correct: a fresh hermetic HOME leaves `~/.cco` a dirty git tree, so
#     lib/reminders.sh warns on EVERY `cco start`, and a gate that escalates
#     because something else is wrong is not a gate (FI-87's own lesson).
#     `_u2a_env` silences all three reminder sources and the Keychain warn, and
#     `_u2a_assert_no_gate_warning` fails loudly if a stray one reappears.
#
#   * In-session `docker run` returns rc 0 with EMPTY stdout (FI-82), so a
#     classifier that read it would see the empty string and could call it
#     agreement. LS-1 bans it statically; LS-3 measures the behaviour.
#
#   * The gate's renderer WRAPS and COLOURS its list, so no §6 sentence ever
#     appears as one line. Text is matched against `_u2a_flat` (ANSI stripped,
#     newlines squeezed), never against raw output.
#
#   * bash 3.2: no heredoc inside `$( )` (INV-B32), empty arrays guarded.
#
#   * A FIXTURE that exports inside `$( )` exports into a subshell and nothing
#     else. Measured here, not anticipated: `_u2a_enduser_fixture` originally
#     echoed its version and set its labels in a command substitution, so every
#     end-user test ran against an UNLABELLED image — both tiers answered
#     `unknown`, LS-5a and LS-5b agreed, and the two tests that exist to differ
#     could not. `_u2a_assert_mock_labels` now asks the mock the question the code
#     asks, before every measurement that depends on the answer.
#
# ── Discrimination, measured ─────────────────────────────────────────
#
# §C2 asks that every rule name what must FAIL when its guard is neutralised, and
# treats any row whose mutation leaves the suite green as an unmeasured guard.
# Run against a sandbox copy of the tree (never the working tree), 36 mutations
# were applied one at a time — each neutralising one guard through a name-only
# redefinition, a Dockerfile edit or the deletion of one guard clause, never by
# rewriting a body — and 36 were caught:
#
#   ID-4  LABEL moved above its ARG · `_cco_version` returns empty
#   P0    the announcement removed
#   PB-1  `_cco_warn_gate` never asks
#   PB-2  `_cco_build_tag_owned` always true · always false (PB-2b, PB-2c)
#   PB-3  `_cco_dev_find_clone` never resolves a clone
#   PB-6  `cmd_build` ends the caller's capture unconditionally
#   LS-1  a `docker run` on the reader's file
#   LS-2  the read keys on `$IMAGE_NAME`
#   LS-3  `_cco_divergence_class` always says `agree`
#   LS-4  `lib/` declared no-bake · a `COPY` the classifier does not declare
#   LS-5  every session is the developer tier · every session is the end-user tier
#   LS-6  `die` downgraded to a `warn`
#   LS-2b both of the above, reaching `cco new`
#   LS-7b the `die` allowed to run on the `--dry-run` path · the inspection made
#         to RETURN at the divergence (exit 0 and the warn both survive that one
#         — only the compose assertion falls, which is why it is there)
#   LS-3b the end-user own-version guard deleted (⇒ a die on an empty operand) ·
#         the developer own-ref guard deleted (⇒ §6.1 row 2's sentence about a
#         commit nobody looked up; exit code and warning count do not move)
#   §6.1  a failed `docker image inspect` not marked unreadable — row 3 collapsing
#         into row 1, caught from BOTH of that route's causes: an image this
#         machine does not have, and a read that fails outright · row 1's own
#         sentence altered · a label holding the literal `unknown` collapsed into
#         "absent" (row 4 into row 1) · the same literal read as a VERSION on the
#         end-user tier (row 4 there becomes a `die` naming "cco unknown" as the
#         builder) · the commit-reachability check skipped (row 2 becomes
#         SILENCE — a diff whose left side does not exist counts zero paths, and
#         zero is `agree`)
#
# ⚠ A NEUTRALISATION MEASURES ONE DIRECTION ONLY. It proves a guard is load-bearing;
# it cannot prove the path that guard sits on is ever reached. For LS-3b the two
# directions come apart, because the failure it prevents is a guard that fires on
# EVERYTHING and the mirror hazard is one that fires on nothing: a classifier that
# answered `unknown` without ever comparing would produce the same single warn and
# the same exit 0, indistinguishable from correct. So both LS-3b tests carry a
# POSITIVE CONTROL — the same fixture, with the oracle PRESENT, must reach its
# terminal answer — and the control asserts the MESSAGE, because an exit code does
# not say which comparison produced it. Two further mutations were applied for
# those, each making one tier answer the guard's own text unconditionally:
#
#   LS-3b (end user)  the tier never reaches the version comparison ⇒ the control
#                     fails (no die, no M5) while the measurement below it passes
#   LS-3b (developer) the tier never reaches the path-class diff ⇒ the control
#                     fails (no M3) while the measurement below it passes
#
# Neither is reachable by neutralising the guard those tests are named for, which
# is the whole reason both halves are written.
#
# One of those rows is recorded because of what stays GREEN under it: the existing
# `…_ls7_dry_run_evaluates_without_gating` survives both LS-7b mutations, because
# it drives the developer tier, which never dies. It was not wrong; it is simply
# blind to that row, which is the whole reason the row is separate.
#
# ⚠ `…_ls3_an_image_with_no_labels_at_all_is_unknown` USED to survive the row-3
# mutation, for the same kind of reason — it asserted the M4 frame and not the
# reason. It no longer does: a read that fails outright IS §6.1 row 3, so the test
# now names the sentence that route owes, and its twin reaches the same sentence
# from the other cause. Two causes, one thing that happened, one text — measured
# rather than assumed. Route 1 was the last reason still matched as a loose
# fragment rather than in M4's `<reason>` slot; it is now asserted in place like
# the other four.

# ── Fixtures ─────────────────────────────────────────────────────────

# A project.yml for a one-repo project, with an OPTIONAL `docker.image` pin —
# LS-2's subject. Called as "$(_u2a_pyml …)": the heredoc lives in the function
# body, never inside the command substitution (bash 3.2 / INV-B32).
# Usage: _u2a_pyml <name> [<image>]
_u2a_pyml() {
    local name="$1" image="${2:-}"
    cat <<YAML
name: $name
description: "u2a divergence fixture"
auth:
  method: oauth
docker:
${image:+  image: $image}
  ports: []
  env: {}
repos:
  - name: dummy-repo
YAML
}

# Silence a git tree so lib/reminders.sh has nothing to say about it. Best effort:
# a tree that cannot be initialised simply keeps whatever it had.
# Usage: _u2a_hush_git <dir>
_u2a_hush_git() {
    local d="$1"
    [[ -d "$d" ]] || return 0
    git -C "$d" rev-parse --git-dir >/dev/null 2>&1 || git -C "$d" init -q >/dev/null 2>&1
    git -C "$d" add -A >/dev/null 2>&1 || true
    git -C "$d" -c user.name=u2a -c user.email=u2a@example.com \
        commit -q -m "u2a fixture baseline" >/dev/null 2>&1 || true
    return 0
}

# The hermetic environment every test in this file starts from: the standard
# setup, the identity-aware docker mock, a Keychain that answers, and NO ambient
# warning. The last one is load-bearing — see the header.
# Usage: _u2a_env <tmpdir>
_u2a_env() {
    local tmpdir="$1"
    setup_cco_env "$tmpdir"
    setup_global_from_defaults "$tmpdir"
    U2A_MOCKBIN="$tmpdir/mockbin"
    setup_mocks "$U2A_MOCKBIN"
    _u2a_mock_docker "$U2A_MOCKBIN"
    _mock_security_with_token "$U2A_MOCKBIN"
    export DOCKER_CALL_LOG="$tmpdir/docker.log"; : > "$DOCKER_CALL_LOG"
    # Defaults for the mock's label store: an image that carries neither label.
    export U2A_LABEL_BUILD_REF="" U2A_LABEL_VERSION="" U2A_LABELS_NULL=0
    export U2A_ABSENT_IMAGE=""
    # (a) `~/.cco` uncommitted — fires on every start in a fresh hermetic HOME.
    _u2a_hush_git "$HOME/.cco"
    export CCO_IN_CONTAINER=0
}

# Create a project AND silence reminder (b) for its repo. Usage mirrors
# create_project, plus an optional `docker.image` pin.
# Usage: _u2a_project <tmpdir> <name> [<image>]
_u2a_project() {
    local tmpdir="$1" name="$2" image="${3:-}"
    create_project "$tmpdir" "$name" "$(_u2a_pyml "$name" "$image")"
    _u2a_hush_git "$tmpdir/repos/$name"
}

# The identity-aware docker mock. It answers `docker image inspect` from the
# label store the test declares, so "which image was inspected, and what did the
# read return" are both observable without a daemon.
#
#   U2A_LABEL_BUILD_REF / U2A_LABEL_VERSION — the label values; EMPTY means the
#     key is absent from the map, which real docker renders as an empty line.
#   U2A_LABELS_NULL=1 — the image carries no Labels map at all (every image built
#     before ID-4 lands). Go's `index` of an untyped nil is a template ERROR, so
#     real docker exits non-zero with nothing on stdout. Both shapes must
#     classify `unknown`, which is why the mock can produce either.
#   U2A_ABSENT_IMAGE — an image name this machine does NOT have: inspecting it
#     answers with docker's own error on stderr and a non-zero exit. This is §6.1
#     row 3's stated cause — LS-2 keys on the RESOLVED `docker.image`, so the name
#     inspected can be one that was never pulled — and it is a DIFFERENT cause from
#     U2A_LABELS_NULL reaching the same "nothing was read at all" state.
#   DOCKER_CALL_LOG — one line per invocation, as mocks.sh's docker does.
#
# ⚠ It is deliberately RICHER than mocks.sh's `image) exit 0`: a stub weaker than
# what it doubles makes every assertion on it vacuous, and `image) exit 0` returns
# rc 0 with empty stdout for EVERY read — which is the one answer LS-3 forbids
# being read as agreement, handed to the code for free.
# Usage: _u2a_mock_docker <dir>
_u2a_mock_docker() {
    local dir="$1"
    mkdir -p "$dir"
    cat > "$dir/docker" <<'MOCK'
#!/usr/bin/env bash
[[ -n "${DOCKER_CALL_LOG:-}" ]] && echo "$*" >> "${DOCKER_CALL_LOG}"

_u2a_labels_json() {
    local out=""
    [[ -n "${U2A_LABEL_BUILD_REF:-}" ]] && out="\"cco.build-ref\":\"${U2A_LABEL_BUILD_REF}\""
    [[ -n "${U2A_LABEL_VERSION:-}" ]]   && out="${out}${out:+,}\"cco.version\":\"${U2A_LABEL_VERSION}\""
    printf '{%s}' "$out"
}

# Render a Go --format template the way `docker image inspect` would: each {{…}}
# action naming a label key becomes that label's value (empty when absent).
_u2a_render() {
    local s="$1" res="" pre act val
    while [[ "$s" == *'{{'* ]]; do
        pre="${s%%\{\{*}"; s="${s#*\{\{}"
        act="${s%%\}\}*}"; s="${s#*\}\}}"
        case "$act" in
            *cco.build-ref*) val="${U2A_LABEL_BUILD_REF:-}" ;;
            *cco.version*)   val="${U2A_LABEL_VERSION:-}" ;;
            *Labels*)        val="$(_u2a_labels_json)" ;;
            *)               val="" ;;
        esac
        res="$res$pre$val"
    done
    printf '%s\n' "$res$s"
}

case "$1" in
    info)    exit 0 ;;
    build)   echo "U2A_DOCKER_BUILD_INVOKED" >&2 ; exit 0 ;;
    compose) echo "U2A_DOCKER_COMPOSE_INVOKED" >&2 ; exit 0 ;;
    ps)      exit 0 ;;
    stop)    exit 0 ;;
    image)
        shift
        [[ "${1:-}" == "inspect" ]] || exit 0
        shift
        fmt=""; img=""
        while [[ $# -gt 0 ]]; do
            case "$1" in
                --format=*) fmt="${1#--format=}"; shift ;;
                --format|-f) fmt="${2:-}"; shift 2 ;;
                *) [[ -n "$img" ]] || img="$1"; shift ;;
            esac
        done
        # The image this machine does not have. Answered BEFORE the format branch,
        # because nothing was read at all — there is no label map to render from.
        if [[ -n "${U2A_ABSENT_IMAGE:-}" && "$img" == "${U2A_ABSENT_IMAGE}" ]]; then
            echo "Error: No such image: $img" >&2
            exit 1
        fi
        if [[ -z "$fmt" ]]; then
            # No --format: the whole object. With no Labels map the field is JSON
            # `null`, not `{}` — a reader that parses this must see the same shape
            # real docker shows for an image that carries no labels.
            if [[ "${U2A_LABELS_NULL:-0}" == "1" ]]; then
                printf '[{"Config":{"Labels":null}}]\n'
            else
                printf '[{"Config":{"Labels":%s}}]\n' "$(_u2a_labels_json)"
            fi
            exit 0
        fi
        if [[ "${U2A_LABELS_NULL:-0}" == "1" ]]; then
            echo "template: :1:2: executing \"\" at <index .Config.Labels …>: error calling index: index of untyped nil" >&2
            exit 1
        fi
        _u2a_render "$fmt"
        exit 0
        ;;
    *) exit 0 ;;
esac
MOCK
    chmod +x "$dir/docker"
}

# A stand-in cco REPO_ROOT of a chosen provenance shape. bin/cco is COPIED (a
# symlink would resolve back to the real repo through bin/cco's own readlink
# loop) and lib/ is copied too, because LS-4b needs a COMMIT that touches a
# `lib/` path and a symlinked lib cannot carry one. The Dockerfile comes along so
# a classifier that reads it finds one — the design declares the bake set in
# `_cco_baked_paths()`, but a fixture that cannot survive either reading measures
# the fixture rather than the rule.
#
#   clone    — a `.git` DIRECTORY with a real commit ⇒ provenance `clone`,
#              `_cco_build_ref` resolvable
#   npm      — sits at …/node_modules/@claude-orchestrator/cco, no `.git`
#              ⇒ provenance `npm`, `_cco_build_ref` = the literal `unknown`
#   gitfile  — a `.git` FILE pointing at a gitdir that does not exist: a worktree
#              shape (ADR-0060 A5) ⇒ provenance `clone`, but `_cco_build_ref`
#              = the literal `unknown`. This is LS-3's `unknown == unknown` trap,
#              and it is the ONLY shape that reaches it: it needs a DEVELOPER-tier
#              session whose own ref is unresolvable.
# Usage: _u2a_fake_root <dir> <version> <clone|npm|gitfile>
_u2a_fake_root() {
    local dir="$1" version="$2" shape="$3"
    mkdir -p "$dir/bin"
    cp "$REPO_ROOT/bin/cco" "$dir/bin/cco"; chmod +x "$dir/bin/cco"
    cp -R "$REPO_ROOT/lib" "$dir/lib"
    cp "$REPO_ROOT/Dockerfile" "$dir/Dockerfile" 2>/dev/null || true
    printf '{ "name": "@claude-orchestrator/cco", "version": "%s" }\n' "$version" > "$dir/package.json"
    case "$shape" in
        clone)
            git -C "$dir" init -q
            git -C "$dir" add -A >/dev/null 2>&1 || true
            git -C "$dir" -c user.name=u2a -c user.email=u2a@example.com \
                commit -q -m "u2a: fake root baseline" >/dev/null 2>&1 || true
            ;;
        gitfile)
            _u2a_detach_git "$dir"
            ;;
        npm) : ;;
        *) fail "fixture broken: unknown _u2a_fake_root shape '$shape'"; return 1 ;;
    esac
    return 0
}

# The worktree shape ADR-0060 A5 recognises: a `.git` FILE whose gitdir does not
# exist. Provenance stays `clone` (still the DEVELOPER tier); `_cco_build_ref`
# answers the literal `unknown`. Replaces whatever git state <dir> had, so it can
# be applied to a tree that was a real clone a moment ago — which is how one
# fixture removes ONE oracle without changing anything else about itself.
# Usage: _u2a_detach_git <dir>
_u2a_detach_git() {
    local dir="$1"
    rm -rf "$dir/.git"
    printf 'gitdir: %s\n' "$dir/../nowhere/.git/worktrees/wt" > "$dir/.git"
}

# The path an `npm` fake root MUST live at for _cco_install_provenance to say so.
# Usage: _u2a_npm_root <tmpdir>
_u2a_npm_root() { printf '%s/node_modules/@claude-orchestrator/cco' "$1"; }

# Run a cco from a chosen REPO_ROOT. Sets U2A_OUT (stdout+stderr merged) and
# U2A_RC, and always returns 0 so a `die` is inspected rather than aborting the
# test. CCO_FRAMEWORK_ROOT points at the real repo so a fake root needs only the
# files its own identity depends on.
# Usage: _u2a_cco <repo_root> <argv...>
_u2a_cco() {
    local root="$1"; shift
    U2A_RC=0
    U2A_OUT=$(CCO_FRAMEWORK_ROOT="$REPO_ROOT" bash "$root/bin/cco" "$@" 2>&1) || U2A_RC=$?
    return 0
}

# The producer's own answer for a tree, so no test compares against a literal.
# Usage: _u2a_build_ref_of <dir>
_u2a_build_ref_of() {
    ( source "$REPO_ROOT/lib/colors.sh"
      source "$REPO_ROOT/lib/utils.sh"
      source "$REPO_ROOT/lib/cmd-build.sh"
      _cco_build_ref "$1" )
}

# Usage: _u2a_version_of <repo_root>
_u2a_version_of() {
    ( source "$REPO_ROOT/lib/colors.sh"
      source "$REPO_ROOT/lib/utils.sh"
      REPO_ROOT="$1"
      _cco_version )
}

# ── Output vocabulary ────────────────────────────────────────────────
#
# The gate colours its badges and WRAPS long messages across indented
# continuation lines, so no §6 sentence ever appears verbatim on one line.
# Flatten before matching text.
# ⚠ carriage returns are deleted too: the pty tests below capture a real terminal,
# where every line ends `\r\n`, and a stray CR inside a flattened message breaks a
# substring match for a reason that has nothing to do with the message.
_u2a_strip_ansi() { printf '%s\n' "${1:-}" | sed "s/$(printf '\033')\[[0-9;]*m//g" | tr -d '\r'; }
_u2a_flat()       { _u2a_strip_ansi "${1:-}" | tr '\n' ' ' | tr -s ' '; }

# How many warnings the run announced. Two worlds, because a `warn` renders at the
# gate when a capture is armed and inline when it is not — and "exactly one" must
# hold in both, or a double emission (ADR-0059 D18) would read as correct.
# Usage: _u2a_warn_total <output>
_u2a_warn_total() {
    local flat hit plain
    flat=$(_u2a_flat "${1:-}")
    hit=$(printf '%s\n' "$flat" | grep -oE '[0-9]+ warnings? for this session' | head -1 || true)
    if [[ -n "$hit" ]]; then printf '%s\n' "${hit%% *}"; return 0; fi
    plain=$(_u2a_strip_ansi "${1:-}" | grep -c '^⚠' | tr -d ' ' || true)
    printf '%s\n' "${plain:-0}"
}

# Usage: _u2a_contains <output> <fragment>
#
# Two views, because the renderer wraps two different ways. A SOFT wrap breaks at a
# space and leaves one behind, which the space-joined view reconstructs. A HARD
# wrap breaks a single token that is longer than the column — a long REPO_ROOT is
# split mid-path, with no space at the break — and only a whitespace-free
# comparison survives it. The character sequence must still be exactly right in
# both; only the wrapping is forgiven.
#
# ⚠ Measured, not anticipated: every message assertion in this file passed against
# a REPO_ROOT of `/workspace/claude-orchestrator` and failed against a longer one.
# A test whose verdict depends on how long the checkout's path happens to be is a
# test that reports the terminal width.
#
# ⚠ What that forgiveness HIDES, recorded so nobody reads these greens as a claim
# about the rendering: on a deep checkout the hard wrap splits the path itself
# (`…/scr` ⏎ `atchpad/mutant`), so M1 and M2 print a REPO_ROOT the user cannot
# copy. That is a property of ADR-0059's renderer, not of §PB — M1 and M2 are
# simply the first messages to carry a full host path into it — so it is reported
# rather than asserted here: a test that failed on it would be measuring the
# renderer under a §6 heading.
_u2a_contains() {
    local hay need
    hay=$(_u2a_flat "$1"); need="$2"
    case "$hay" in *"$need"*) return 0 ;; esac
    hay=$(printf '%s' "$hay"  | tr -d '[:space:]')
    need=$(printf '%s' "$need" | tr -d '[:space:]')
    case "$hay" in *"$need"*) return 0 ;; esac
    return 1
}

# Fail unless the run announced no warning at all. Used as the negative control
# everywhere a rule's contract is SILENCE — the assertion that a stray ambient
# warning would otherwise quietly satisfy.
# Usage: _u2a_assert_no_gate_warning <label> <output>
_u2a_assert_no_gate_warning() {
    local label="$1" out="$2" n
    n=$(_u2a_warn_total "$out")
    [[ "$n" == "0" ]] && return 0
    fail "$label: expected NO warning, the run announced $n:"$'\n'"$(_u2a_strip_ansi "$out")"
    return 1
}

# Was `docker build` invoked? (the mock logs one line per invocation)
_u2a_docker_built()    { grep -qE '^build( |$)'   "${DOCKER_CALL_LOG:-/nonexistent}" 2>/dev/null; }
_u2a_docker_composed() { grep -qE '^compose( |$)' "${DOCKER_CALL_LOG:-/nonexistent}" 2>/dev/null; }

# ── The live prompt ──────────────────────────────────────────────────
#
# PB-5b's contract is behavioural — "answering `a`: `docker build` is NEVER
# invoked" — and it cannot be reached without a real terminal: `_cco_have_tty` is
# the single interactivity test and `bin/test` forces it off suite-wide, because a
# prompt whose text the runner's capture swallows is a silent hang.
#
# So this file allocates a pty of its own, with its own deadline. It answers only
# when the EXPECTED prompt appears, so a run that never asks times out and reports
# its transcript rather than passing quietly; and it never touches the ambient
# terminal, so the runner's capture is unaffected.
#
# ⚠ Requires python3 (stdlib `pty`). helpers.sh already depends on python3 for
# assert_valid_compose, so this is not a new dependency — but where it is absent
# the live half of PB-5b is NOT measured, and its static twin
# (test_u2a_pb5b_gate_precedes_the_docker_build) is what still holds.
_u2a_pty_driver() {
    local path="$1"
    cat > "$path" <<'PY'
import os, pty, sys, select, signal, time

timeout = float(sys.argv[1]); trigger = sys.argv[2]; answer = sys.argv[3]
assert sys.argv[4] == '--'
cmd = sys.argv[5:]

pid, fd = pty.fork()
if pid == 0:
    try:
        os.execvp(cmd[0], cmd)
    except Exception:
        os._exit(127)

buf = b''
sent = False
deadline = time.time() + timeout
eof = False
while not eof:
    if time.time() > deadline:
        try: os.kill(pid, signal.SIGKILL)
        except OSError: pass
        os.waitpid(pid, 0)
        sys.stdout.write(buf.decode('utf-8', 'replace'))
        sys.stdout.write('\n__PTY_RC=124__\n')
        sys.exit(0)
    r, _, _ = select.select([fd], [], [], 0.2)
    if r:
        try:
            data = os.read(fd, 4096)
        except OSError:
            eof = True; break
        if not data:
            eof = True; break
        buf += data
        if not sent and trigger.encode() in buf:
            time.sleep(0.1)
            os.write(fd, (answer + '\n').encode())
            sent = True
_, status = os.waitpid(pid, 0)
rc = os.waitstatus_to_exitcode(status) if hasattr(os, 'waitstatus_to_exitcode') else (status >> 8)
sys.stdout.write(buf.decode('utf-8', 'replace'))
sys.stdout.write('\n__PTY_RC=%d__\n' % rc)
PY
}

# Run <argv...> on a pty, answering <answer> once <trigger> appears. Sets U2A_OUT
# (the terminal transcript, trailer removed) and U2A_RC (124 = the prompt never
# came). Returns 1 when python3 is unavailable, so the caller can say so.
# Usage: _u2a_pty <tmpdir> <trigger> <answer> -- <argv...>
_u2a_pty() {
    local tmpdir="$1" trigger="$2" answer="$3"; shift 3
    [[ "${1:-}" == "--" ]] || { fail "_u2a_pty: missing '--' before the command"; return 1; }
    shift
    command -v python3 >/dev/null 2>&1 || return 1
    local driver="$tmpdir/u2a-pty.py" raw
    _u2a_pty_driver "$driver"
    # CCO_NONINTERACTIVE is exported suite-wide by bin/test and would force
    # _cco_have_tty() false in the child — the pty exists precisely to reach the
    # branch it suppresses, so it is stripped for this one invocation.
    raw=$(env -u CCO_NONINTERACTIVE CCO_FRAMEWORK_ROOT="$REPO_ROOT" \
              python3 "$driver" 30 "$trigger" "$answer" -- "$@" 2>&1)
    U2A_RC=$(printf '%s\n' "$raw" | sed -n 's/^__PTY_RC=\([0-9]*\)__$/\1/p' | tail -1 || true)
    [[ -n "$U2A_RC" ]] || U2A_RC=125
    U2A_OUT=$(printf '%s\n' "$raw" | grep -v '^__PTY_RC=[0-9]*__$' || true)
    return 0
}

# ═══════════════════════════════════════════════════════════════════════
# ID-4 — the image gains `cco.version`
# ═══════════════════════════════════════════════════════════════════════
#
# Why a SECOND identity field, and not just `cco.build-ref`: an npm/brew install's
# REPO_ROOT has no `.git`, so `_cco_build_ref` returns the literal `unknown` and
# the path-class diff is structurally uncomputable for an end user. Without
# `cco.version`, §LS's end-user tier could never fire — an unreachable guard,
# which §C2 forbids. The two oracles are coarse and fine on purpose: a release
# discriminates for the user who moves between releases, a commit for the
# developer who moves between commits.

test_u2a_id4_dockerfile_labels_the_cco_version_after_its_arg() {
    local df="$REPO_ROOT/Dockerfile"
    local label_hit arg_hit from_hit label_ln arg_ln from_ln

    # Line numbers are read WITHOUT a pipeline: the status of `grep | head` is
    # head's, so a grep that matched nothing would report success with an empty
    # value (the idiom test_build.sh:220-248 already carries for cco.build-ref).
    label_hit=$(grep -nE '^[[:space:]]*LABEL[[:space:]].*cco\.version' "$df" || true)
    [[ -n "$label_hit" ]] \
        || fail "ID-4: the Dockerfile must declare LABEL cco.version — without it §LS's end-user tier has no oracle and can never fire" || return 1
    label_hit=${label_hit%%$'\n'*}; label_ln=${label_hit%%:*}

    # It must INTERPOLATE the arg. A literal would bake THIS release's version
    # into every future image — an oracle that always agrees.
    [[ "$label_hit" == *'$CCO_VERSION'* || "$label_hit" == *'${CCO_VERSION}'* ]] \
        || fail "ID-4: LABEL cco.version must interpolate \$CCO_VERSION, got: $label_hit" || return 1

    arg_hit=$(grep -nE '^[[:space:]]*ARG[[:space:]]+CCO_VERSION([[:space:]=]|$)' "$df" || true)
    [[ -n "$arg_hit" ]] \
        || fail "ID-4: the Dockerfile must declare ARG CCO_VERSION" || return 1
    arg_hit=${arg_hit%%$'\n'*}; arg_ln=${arg_hit%%:*}

    # THE failure this static test exists to catch: a LABEL placed before its ARG
    # is accepted by the builder and silently bakes an EMPTY value — an image that
    # reports `unknown` forever while every presence assertion stays green.
    [[ $arg_ln -lt $label_ln ]] \
        || fail "ID-4: LABEL cco.version must come AFTER ARG CCO_VERSION (arg=$arg_ln, label=$label_ln) — before it, the interpolation resolves to empty" || return 1

    # Same failure, second cause: an ARG is stage-scoped, so a LABEL in a later
    # stage than its ARG also interpolates to empty. Both must sit in the final stage.
    from_hit=$(grep -nE '^FROM[[:space:]]' "$df" || true)
    [[ -n "$from_hit" ]] || fail "fixture broken: no FROM line in the Dockerfile" || return 1
    from_ln=$(printf '%s\n' "$from_hit" | tail -1); from_ln=${from_ln%%:*}
    [[ $arg_ln -gt $from_ln && $label_ln -gt $from_ln ]] \
        || fail "ID-4: ARG ($arg_ln) and LABEL ($label_ln) must both be in the final stage (last FROM at $from_ln) — an ARG does not cross stages" || return 1
    return 0
}

test_u2a_id4_build_passes_the_cco_version_build_arg_with_a_value() {
    # 🔴 The assertion is on the VALUE, not on the key. `version=${CCO_VERSION:-}`
    # sat in lib/utils.sh present-and-EMPTY for a release precisely because the
    # only thing looking at it asked whether the field was there. A build-arg whose
    # value is empty bakes an empty label, and an empty label is `unknown` — the
    # end-user tier silently unreachable again.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"

    local want; want=$(_u2a_version_of "$REPO_ROOT")
    [[ -n "$want" ]] \
        || fail "fixture broken: _cco_version() produced nothing, so the value assertion would pass on an empty emission" || return 1

    _u2a_cco "$REPO_ROOT" build
    [[ "$U2A_RC" -eq 0 ]] \
        || fail "ID-4: the build-arg must not change the build's outcome, got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    local got
    got=$(grep -oE 'CCO_VERSION=[^[:space:]]*' "$DOCKER_CALL_LOG" | head -1 || true)
    [[ -n "$got" ]] \
        || fail "ID-4: 'cco build' must pass --build-arg CCO_VERSION, the docker invocation carried none:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1
    got=${got#CCO_VERSION=}
    [[ -n "$got" ]] \
        || fail "ID-4: --build-arg CCO_VERSION= was passed EMPTY — the label would bake empty and the image would report 'unknown' forever" || return 1
    assert_equals "$want" "$got" \
        "ID-4: the build-arg must carry the single producer's version, not a literal" || return 1
    return 0
}

# ═══════════════════════════════════════════════════════════════════════
# §PB — production: the `cco build` decision point
# ═══════════════════════════════════════════════════════════════════════
#
# What is wrong today (FI-87, measured): on the ONE verb that rewrites the shared
# tag, `cmd_build` never arms a capture and never calls `_cco_warn_gate`, so there
# is no pause mechanism at all. In the observed incident the prompt appeared only
# because two unrelated config-hygiene warnings were also present — and a gate
# that fires only when something else is wrong is not a gate. That is why every
# test below runs from `_u2a_env`, which leaves nothing else wrong.
#
# The condition is scoped by the PROPERTY — "this invocation writes tag T, and T is
# not the tag this CLI's environment owns" — never by a verb list, so nothing here
# asserts a list of verbs.

# M1, with this run's real values substituted. Verbatim from §6.
# Usage: _u2a_m1 <image> <provenance> <repo_root> <build_ref> <current_ref>
_u2a_m1() {
    printf "this build overwrites '%s' — the tag your real sessions use — with code from a %s cco at %s (%s). That tag currently holds %s. To build the developer image instead, run 'cco --dev build'." \
        "$1" "$2" "$3" "$4" "$5"
}

# M2, likewise. Usage: _u2a_m2 <pwd_clone> <repo_root>
_u2a_m2() {
    printf "you are standing in the cco clone at %s, but this cco builds from %s. The image will be built from %s, not from the tree you are in. Run '%s/bin/cco build' to build that tree." \
        "$1" "$2" "$2" "$1"
}

test_u2a_pb2_clone_build_of_the_production_tag_warns_once() {
    # Row 4 of PB-2's ownership table: provenance `clone`, tag = the production
    # repository ⇒ NOT owned ⇒ M1. This is FI-87 exactly. CT1 makes the remedy a
    # confirmation and never a refusal, so the run still succeeds.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    # A distinctive current ref, so "the message names what the tag holds now"
    # cannot be satisfied by this tree's own ref appearing twice.
    export U2A_LABEL_BUILD_REF="main@dead6ee"

    local ref; ref=$(_u2a_build_ref_of "$REPO_ROOT")
    [[ -n "$ref" ]] || fail "fixture broken: _cco_build_ref produced nothing" || return 1

    _u2a_cco "$REPO_ROOT" build
    [[ "$U2A_RC" -eq 0 ]] \
        || fail "PB-2: CT1 makes the remedy a confirmation, never a refusal — got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # Components first, so a failure says WHICH fact is missing…
    local bad=""
    _u2a_contains "$U2A_OUT" "this build overwrites 'claude-orchestrator:latest'" \
        || bad+="  M1 must name the TAG it is about to overwrite"$'\n'
    _u2a_contains "$U2A_OUT" "with code from a clone cco at $REPO_ROOT ($ref)" \
        || bad+="  M1 must name the provenance, REPO_ROOT and the build ref of the code going in"$'\n'
    _u2a_contains "$U2A_OUT" "That tag currently holds main@dead6ee." \
        || bad+="  M1 must name what the tag holds NOW — the half that says what is being lost"$'\n'
    _u2a_contains "$U2A_OUT" "run 'cco --dev build'" \
        || bad+="  M1 must name the one-keystroke alternative (CT1: a confirmation, not a --force workflow)"$'\n'
    [[ -z "$bad" ]] \
        || fail "PB-2/M1 is incomplete:"$'\n'"$bad"$'\n'"got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # …then the whole §6 sentence, which is what the message table specifies.
    _u2a_contains "$U2A_OUT" "$(_u2a_m1 "claude-orchestrator:latest" "clone" "$REPO_ROOT" "$ref" "main@dead6ee")" \
        || fail "PB-2: M1 must render §6's text verbatim, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # Exactly one — a second copy is ADR-0059 D18's double rendering, and a second
    # DIFFERENT warning would mean the gate is escalating on something else.
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "PB-2: the ownership condition is ONE warning; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

test_u2a_pb2_prompt_is_the_overwrite_form() {
    # PB-1: the gate is ADR-0059's, with ONE change — the prompt string is
    # parameterised. `cco build` must not ask "Start the session anyway?"; the
    # verb writes an image, and the question has to name what it is about to do.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export U2A_LABEL_BUILD_REF="main@dead6ee"

    if ! _u2a_pty "$tmpdir" "[S/a]" "" -- bash "$REPO_ROOT/bin/cco" build; then
        echo "NOT MEASURED (python3 absent): PB-2's live prompt form"
        return 0
    fi
    [[ "$U2A_RC" != "124" ]] \
        || fail "PB-2/M12: the clone build never asked anything — no pause reached in 30s. Transcript:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "Overwrite 'claude-orchestrator:latest' anyway? [S/a]" \
        || fail "PB-1/M12: the prompt must be the parameterised overwrite form, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "Start the session anyway?" \
        && { fail "PB-1: 'cco build' must not inherit cco start's prompt text — it is not starting a session"; return 1; }

    # Bare Enter was the answer: PB-5's first row says that builds.
    assert_equals "0" "$U2A_RC" \
        "PB-5: a confirmed build must succeed; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_docker_built \
        || fail "PB-5: bare Enter confirms — docker was never asked to build:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1
    return 0
}

test_u2a_pb5_a_clean_build_asks_nothing_on_a_tty() {
    # PB-5's second row, and the one the design records EXPLICITLY so it is not
    # copied wrong: `cco build` does NOT inherit ADR-0059 D20's always-pause. D20's
    # rationale is the TUI handover — everything cco printed vanishes the moment
    # Claude Code opens. `cco build` hands the terminal to `docker build`, whose
    # output the user can scroll. So the pause is D1's rule (a `warn` gates), not a
    # property of the run — and copying D20 here would put a prompt on every clean
    # build in this repo's own CI.
    #
    # An explicitly named tag is owned (PB-2c), so this run has nothing to say.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export CCO_IMAGE_NAME="cco-clean-build-probe:test"

    if ! _u2a_pty "$tmpdir" "[S/a]" "" -- bash "$REPO_ROOT/bin/cco" build; then
        echo "NOT MEASURED (python3 absent): PB-5's clean-build silence on a tty"
        return 0
    fi
    [[ "$U2A_RC" != "124" ]] \
        || fail "PB-5: a clean build BLOCKED on a terminal for 30s — it asked a question it has nothing to ask about. Transcript:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "[S/a]" \
        && { fail "PB-5: a build with no warning must render nothing extra and ASK NOTHING — 'cco build' does not inherit D20's always-pause; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    assert_equals "0" "$U2A_RC" \
        "PB-5: the clean build must succeed; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_docker_built \
        || fail "PB-5: the clean build never reached docker:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1
    return 0
}

test_u2a_pb2b_dev_build_carries_no_ownership_warn() {
    # PB-2b: `--dev` is the designed path and the mode exists to REMOVE friction;
    # the dev-mapped repository is owned by definition.
    #
    # The absence is only evidence if the same invocation speaks without the flag,
    # so the un-flagged run is a PRECONDITION here — otherwise a binary that emits
    # nothing at all passes this test.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export U2A_LABEL_BUILD_REF="main@dead6ee"

    _u2a_cco "$REPO_ROOT" build
    local plain_n; plain_n=$(_u2a_warn_total "$U2A_OUT")
    [[ "$plain_n" -ge 1 ]] \
        || { fail "precondition: the un-flagged clone build must warn (PB-2), or PB-2b's absence measures nothing"; return 1; }
    _u2a_contains "$U2A_OUT" "this build overwrites 'claude-orchestrator:latest'" \
        || { fail "precondition: the un-flagged build's warning must be M1, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }

    : > "$DOCKER_CALL_LOG"
    export CCO_DEV_REPO="$REPO_ROOT"      # dispatch to THIS tree: no second binary
    _u2a_cco "$REPO_ROOT" --dev build
    [[ "$U2A_RC" -eq 0 ]] \
        || fail "PB-2b: 'cco --dev build' must run, got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # Fixture soundness: the dev branch really was taken — the mapping forks the
    # REPOSITORY name, never the tag (ADR-0060 D3).
    grep -qE '\-t[[:space:]]+[^[:space:]]*-dev:' "$DOCKER_CALL_LOG" \
        || fail "fixture broken: '--dev build' did not target a -dev repository, so 'no ownership warn' proves nothing:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1

    _u2a_contains "$U2A_OUT" "this build overwrites" \
        && { fail "PB-2b: the dev-mapped repository is owned — no ownership warn is allowed on the mode that exists to remove friction, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

test_u2a_pb2c_explicit_image_name_carries_no_ownership_warn() {
    # PB-2c: row 9 of the combination table — the user typed the name, so the act
    # is already deliberate and the gate has nothing to add. Same precondition
    # discipline as PB-2b.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export U2A_LABEL_BUILD_REF="main@dead6ee"

    _u2a_cco "$REPO_ROOT" build
    _u2a_contains "$U2A_OUT" "this build overwrites 'claude-orchestrator:latest'" \
        || { fail "precondition: the default-tag clone build must warn (PB-2), or PB-2c's absence measures nothing"; return 1; }

    : > "$DOCKER_CALL_LOG"
    export CCO_IMAGE_NAME="cco-explicit-probe:test"
    _u2a_cco "$REPO_ROOT" build
    [[ "$U2A_RC" -eq 0 ]] \
        || fail "PB-2c: an explicit CCO_IMAGE_NAME build must run, got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    grep -qFe "cco-explicit-probe:test" "$DOCKER_CALL_LOG" \
        || fail "fixture broken: CCO_IMAGE_NAME did not reach the build, so 'no ownership warn' proves nothing:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1

    _u2a_contains "$U2A_OUT" "this build overwrites" \
        && { fail "PB-2c: an explicitly named tag is owned by the user who named it, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

test_u2a_pb3_standing_in_a_clone_while_another_cco_builds_warns_once() {
    # PB-3 is FI-86's incident shape: the npm cco rebuilds the published tree while
    # the operator stands in a checkout. The tag IS owned by the npm environment,
    # so PB-2 stays silent — what must fire is the TREE clause, and it must name
    # BOTH trees, because the whole confusion is which one is being baked.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"

    local npm; npm=$(_u2a_npm_root "$tmpdir")
    _u2a_fake_root "$npm" "0.6.0" npm || return 1

    # The tree the operator is STANDING in: enough to satisfy _cco_dev_clone_at
    # (an executable bin/cco and a package.json naming the package) — the resolver
    # bin/cco already owns for --dev, reused rather than reinvented.
    local standing="$tmpdir/standing-clone"
    mkdir -p "$standing/bin"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$standing/bin/cco"; chmod +x "$standing/bin/cco"
    printf '{ "name": "@claude-orchestrator/cco", "version": "0.9.9" }\n' > "$standing/package.json"

    local rc=0 out
    out=$( cd "$standing" && CCO_FRAMEWORK_ROOT="$REPO_ROOT" bash "$npm/bin/cco" build 2>&1 ) || rc=$?
    [[ $rc -eq 0 ]] \
        || fail "PB-3: the tree clause is a warning, never a refusal — got rc=$rc:"$'\n'"$(_u2a_strip_ansi "$out")" || return 1

    local bad=""
    _u2a_contains "$out" "you are standing in the cco clone at $standing" \
        || bad+="  M2 must name the tree the operator is IN"$'\n'
    _u2a_contains "$out" "but this cco builds from $npm" \
        || bad+="  M2 must name the tree that will actually be baked"$'\n'
    _u2a_contains "$out" "Run '$standing/bin/cco build' to build that tree." \
        || bad+="  M2 must name the executable remedy — the binary in the tree you meant"$'\n'
    [[ -z "$bad" ]] \
        || fail "PB-3/M2 is incomplete:"$'\n'"$bad"$'\n'"got:"$'\n'"$(_u2a_strip_ansi "$out")" || return 1

    _u2a_contains "$out" "$(_u2a_m2 "$standing" "$npm")" \
        || fail "PB-3: M2 must render §6's text verbatim, got:"$'\n'"$(_u2a_strip_ansi "$out")" || return 1

    # One warning: an npm cco writing the production tag OWNS it (PB-2 row 3), so
    # the ownership clause must stay silent here. Two warnings would mean the
    # ownership predicate is firing on provenance it was told to accept.
    assert_equals "1" "$(_u2a_warn_total "$out")" \
        "PB-3: the tree clause alone — an npm cco owns the production tag, so M1 must not also fire; got:"$'\n'"$(_u2a_strip_ansi "$out")" || return 1
    return 0
}

test_u2a_pb3_tree_clause_is_silent_outside_a_clone() {
    # The other half of PB-3's predicate, and the one the "compare $PWD to $PWD"
    # mutation cannot fake: run the SAME binary from a directory that is not
    # inside any cco clone, and nothing must be said.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"

    local npm; npm=$(_u2a_npm_root "$tmpdir")
    _u2a_fake_root "$npm" "0.6.0" npm || return 1
    local elsewhere="$tmpdir/elsewhere"; mkdir -p "$elsewhere"

    local rc=0 out
    out=$( cd "$elsewhere" && CCO_FRAMEWORK_ROOT="$REPO_ROOT" bash "$npm/bin/cco" build 2>&1 ) || rc=$?
    [[ $rc -eq 0 ]] || fail "PB-3 (negative): the build must succeed, got rc=$rc:"$'\n'"$(_u2a_strip_ansi "$out")" || return 1
    _u2a_contains "$out" "you are standing in the cco clone" \
        && { fail "PB-3: the tree clause must not fire outside a cco clone, got:"$'\n'"$(_u2a_strip_ansi "$out")"; return 1; }
    _u2a_assert_no_gate_warning "PB-3 (negative)" "$out" || return 1
    return 0
}

test_u2a_pb5a_noninteractive_renders_and_builds() {
    # PB-5a: CI, a capture, and B1's future `cco update → cco build` all arrive
    # without a terminal. The messages must still be rendered — silence would make
    # the whole gate invisible exactly where nobody is watching — and the build
    # must still run: a gate that `die`s without a tty breaks every one of them.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export U2A_LABEL_BUILD_REF="main@dead6ee"
    export CCO_NONINTERACTIVE=1

    _u2a_cco "$REPO_ROOT" build
    assert_equals "0" "$U2A_RC" \
        "PB-5a: no tty ⇒ render, do not ask, PROCEED; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "this build overwrites 'claude-orchestrator:latest'" \
        || fail "PB-5a: the warning must still be RENDERED without a tty — an unrendered gate is an invisible one, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "[S/a]" \
        && { fail "PB-5a: nothing may be ASKED without a tty (D11), got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    _u2a_docker_built \
        || fail "PB-5a: the build must run; docker was never asked to build:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1
    return 0
}

# Echo <function>'s body from <file>, numbered from 1 within the function.
# (test_warn_capture.sh carries the same pair for `_start_launch`; it is duplicated
# rather than shared because bin/test sources test files in filename order and
# this one is read before that one.)
_u2a_fn_body() {
    awk -v want="^$2\\\\(\\\\)" '$0 ~ want { inside=1 } inside { print } inside && /^}/ { exit }' "$1"
}

# Echo the 1-based index of the first line of <body> matching <pattern>, or 0.
# COMMENT LINES ARE SKIPPED — this repo explains its mechanisms in prose right
# beside them, and a comment naming `docker build` several lines early makes a
# correct order read as a violation.
_u2a_line_of() {
    printf '%s\n' "$1" | awk -v pat="$2" '
        { l=$0; sub(/^[ \t]+/, "", l); if (l ~ /^#/) next }
        $0 ~ pat { print NR; found=1; exit }
        END { if (!found) print 0 }'
}

test_u2a_pb5b_gate_precedes_the_docker_build() {
    # PB-5b's mutation, read statically: "moving the gate after `docker build`".
    # After it, the tag has already been overwritten by the time the question is
    # asked — which is the entire point of the gate, so the ordering is the
    # property, not the prompt. Static because it holds even where no pty exists.
    local f="$REPO_ROOT/lib/cmd-build.sh" body gate_ln build_ln
    body=$(_u2a_fn_body "$f" cmd_build)
    [[ -n "$body" ]] || fail "fixture broken: cmd_build() not found in $f" || return 1

    gate_ln=$(_u2a_line_of "$body" '_cco_warn_gate')
    [[ "$gate_ln" != "0" ]] \
        || fail "PB-1: cmd_build must call _cco_warn_gate — the ONE verb that rewrites the shared tag currently has no pause mechanism at all (FI-87)" || return 1

    build_ln=$(_u2a_line_of "$body" 'docker[[:space:]]+build')
    [[ "$build_ln" != "0" ]] \
        || fail "fixture broken: no 'docker build' invocation found inside cmd_build" || return 1

    [[ "$gate_ln" -lt "$build_ln" ]] \
        || fail "PB-5b: the gate (line $gate_ln of cmd_build) must run BEFORE 'docker build' (line $build_ln) — after it, the tag is already overwritten when the question is asked" || return 1
    return 0
}

test_u2a_pb5b_answering_abort_never_invokes_docker_build() {
    # The behavioural half. `a` at the prompt ⇒ nothing is built, and the exit is
    # 0: an abort is a user DECISION, not an error (mirroring `cco start`'s).
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export U2A_LABEL_BUILD_REF="main@dead6ee"

    if ! _u2a_pty "$tmpdir" "[S/a]" "a" -- bash "$REPO_ROOT/bin/cco" build; then
        echo "NOT MEASURED (python3 absent): PB-5b's live abort. The ordering it depends on is pinned by test_u2a_pb5b_gate_precedes_the_docker_build."
        return 0
    fi
    # The prompt has to have ARRIVED, or `a` was never answered and every
    # assertion below would be about a run that simply built without asking.
    [[ "$U2A_RC" != "124" ]] \
        || fail "PB-5b: no prompt appeared in 30s, so the abort path was never reached. Transcript:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "[S/a]" \
        || fail "PB-5b: the build never asked anything, so nothing was aborted — the gate is absent, not answered. Transcript:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    _u2a_docker_built \
        && { fail "PB-5b: 'a' was answered and docker was STILL asked to build — the tag is overwritten before the question is answered:"$'\n'"$(cat "$DOCKER_CALL_LOG")"; return 1; }
    assert_equals "0" "$U2A_RC" \
        "PB-5b: an abort is a user decision, not an error — exit 0, mirroring cco start's abort" || return 1
    _u2a_contains "$U2A_OUT" "Aborted — no image built." \
        || fail "PB-5b: the abort must say what did NOT happen, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

test_u2a_pb6_a_caller_armed_capture_survives_cmd_build() {
    # PB-6: `_cco_warn_capture_begin` is idempotent but `_end` DESTROYS the buffer
    # (flush, `rm -f`, unset). B1 will call `cco build` from inside `cco update`,
    # so a `cmd_build` that ends the capture unconditionally takes the OUTER verb's
    # buffer with it: what that verb had deferred is printed early, and what it
    # defers afterwards prints inline — the double rendering ADR-0059 D18 exists to
    # end, reintroduced through the back door.
    #
    # Rule: arm and end are PAIRED BY THE FRAME THAT ARMED. cmd_build records
    # whether `_CCO_WARN_LOG` was empty before it armed, and ends only if it was.
    #
    # Measured in-process, because that is the shape B1 will have: `cco update`
    # calls `cmd_build` as a FUNCTION in its own shell. A child `cco` would be a
    # different measurement — the buffer is flushed on any exit path, so the
    # process boundary answers a question nobody asked. `IMAGE_NAME` is the
    # dispatcher's global (bin/cco:44) and is supplied here for the same reason.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    local stage="$tmpdir/pb6.stage"; : > "$stage"

    (
        cd "$REPO_ROOT" || exit 1
        source "$REPO_ROOT/lib/colors.sh"
        source "$REPO_ROOT/lib/utils.sh"
        source "$REPO_ROOT/lib/paths.sh"
        source "$REPO_ROOT/lib/yaml.sh"
        source "$REPO_ROOT/lib/index.sh"
        source "$REPO_ROOT/lib/cmd-build.sh"
        IMAGE_NAME="claude-orchestrator:latest"

        # The OUTER frame arms the buffer, exactly as `cco update` would.
        # (No `local` — this is a bare subshell, not a function.)
        _cco_warn_capture_begin
        outer_log="${_CCO_WARN_LOG:-}"
        printf 'armed=%s\n' "${outer_log:-<none>}" >> "$stage"
        [[ -n "$outer_log" ]] || exit 0

        cmd_build >/dev/null 2>&1
        printf 'returned=%s\n' "$?" >> "$stage"
        printf 'log_now=%s\n' "${_CCO_WARN_LOG:-<unset>}" >> "$stage"
        printf 'file_exists=%s\n' "$([[ -f "${_CCO_WARN_LOG:-/nonexistent}" ]] && echo yes || echo no)" >> "$stage"

        # The consequence, not just the handle: a warning the outer verb emits
        # AFTER the nested build must still be captured (silent here, rendered at
        # the outer gate), never printed on the spot.
        after=$(warn "an outer condition, after the nested build" 2>&1)
        printf 'after_warn_printed=%s\n' "$([[ -n "$after" ]] && echo yes || echo no)" >> "$stage"
    )

    local armed; armed=$(sed -n 's/^armed=//p' "$stage")
    [[ -n "$armed" && "$armed" != "<none>" ]] \
        || fail "fixture broken: _cco_warn_capture_begin did not arm a buffer (stage: $(tr '\n' ' ' < "$stage"))" || return 1
    grep -q '^returned=' "$stage" \
        || fail "PB-6: cmd_build terminated its caller's shell instead of returning — a verb that cannot be CALLED cannot be nested (stage: $(tr '\n' ' ' < "$stage"))" || return 1

    local log_now file_exists after_printed
    log_now=$(sed -n 's/^log_now=//p' "$stage")
    file_exists=$(sed -n 's/^file_exists=//p' "$stage")
    after_printed=$(sed -n 's/^after_warn_printed=//p' "$stage")

    assert_equals "$armed" "$log_now" \
        "PB-6: after cmd_build the caller's buffer path must be unchanged — it ended (or replaced) a capture it did not arm" || return 1
    assert_equals "yes" "$file_exists" \
        "PB-6: cmd_build deleted the caller's buffer file; every warning the outer verb had deferred went with it" || return 1
    assert_equals "no" "$after_printed" \
        "PB-6: after cmd_build the outer capture no longer defers — the outer verb's later warnings print inline instead of at its own gate (ADR-0059 D18)" || return 1
    return 0
}

# ═══════════════════════════════════════════════════════════════════════
# §LS — launch: `cco start` and `cco new`
# ═══════════════════════════════════════════════════════════════════════

test_u2a_ls1_identity_is_read_with_image_inspect_never_docker_run() {
    # LS-1 is a LINT, not a convention, because the failure it prevents LOOKS like
    # success: inside a cco session `docker run` returns rc 0 with EMPTY stdout
    # (FI-82), and `docker run <img> <cmd>` without `--entrypoint` does not even
    # replace the ENTRYPOINT — it launches Claude Code and exits 0. A classifier
    # reading that would see an empty label and could call it agreement.
    #
    # Self-locating: the rule is applied to whichever files actually read a `cco.`
    # identity label, so it does not go stale when the reader moves.
    local esc; esc=$(printf '\033')
    local files f uncommented bad="" readers=0
    files=$(grep -rlE 'cco\.(build-ref|version)' "$REPO_ROOT/lib" 2>/dev/null || true)
    [[ -n "$files" ]] \
        || fail "LS-1: no file under lib/ reads a cco identity label — the launch classifier has no reader at all" || return 1

    for f in $files; do
        # Comments are stripped first: this repo states its rules in prose beside
        # the code, and lib/utils.sh already carries the sentence 'NEVER docker run'.
        # A lint that matched it would fail on the very warning that enforces it.
        uncommented=$(sed 's/#.*$//' "$f")
        case "$uncommented" in
            *"docker image inspect"*) readers=$(( readers + 1 )) ;;
            *) continue ;;   # mentions a label but does not read it (e.g. a table)
        esac
        case "$uncommented" in
            *"docker run"*) bad+="  ${f#$REPO_ROOT/}: reads an identity label AND contains 'docker run'"$'\n' ;;
        esac
    done

    [[ "$readers" -ge 1 ]] \
        || fail "LS-1: the identity must be read with 'docker image inspect'; no reader in lib/ uses it" || return 1
    [[ -z "$bad" ]] \
        || fail "LS-1: the identity read path must never use 'docker run' — in-session it returns rc 0 with empty stdout (FI-82), a false success this repo has already paid for:"$'\n'"$bad" || return 1
    return 0
}

test_u2a_ls2_identity_reads_the_resolved_image_not_the_default() {
    # LS-2: `check_image` runs BEFORE `docker.image` is resolved, so a
    # project-pinned image is never the one it validated. ADR-0060 D7 calls §6.2
    # "the only cover for a project that pins docker.image" — a claim that is only
    # true if the check keys on the RESOLVED image.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    local pinned="myorg/custom-probe:v9"
    _u2a_project "$tmpdir" "pinned-proj" "$pinned"

    # Fixture soundness first, on the inspection path: the pin really IS resolved,
    # so "the inspect names it" is a statement about the check and not about a
    # project.yml nobody read.
    _u2a_cco "$REPO_ROOT" start pinned-proj --dry-run
    [[ "$U2A_RC" -eq 0 ]] \
        || fail "LS-2: the dry-run must succeed, got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "Image: $pinned" \
        || fail "fixture broken: docker.image was not resolved to $pinned, so LS-2 measures nothing:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # …then the real launch, which is the path the pin has to survive. The docker
    # mock makes this daemon-free; what is measured is WHICH image was inspected.
    : > "$DOCKER_CALL_LOG"
    _u2a_cco "$REPO_ROOT" start pinned-proj
    grep -qE "^image inspect .*${pinned//\//\\/}" "$DOCKER_CALL_LOG" \
        || fail "LS-2: the identity read must name the RESOLVED image ($pinned), not \$IMAGE_NAME — a pinned project is otherwise never checked. docker was asked:"$'\n'"$(cat "$DOCKER_CALL_LOG")" || return 1
    return 0
}

# ── LS-3 — `unknown` is never agreement ──────────────────────────────
#
# Requirement 4, verbatim: "Never report agreement it cannot prove: a missing
# label, an unreachable commit, an unreadable channel must render `unknown` —
# never silence, never `ok`." And `unknown` is a `warn`, never a `die`: blocking
# every image built before this landed would be "a system that stops working".
#
# The three tests below are the three ways a read can fail to answer. Each must
# produce EXACTLY ONE warning — the two failure modes a naive reader has are
# silence (it treated the empty read as agreement) and a `die` (it treated an
# unanswered question as a proven divergence).

# M4 with its `<reason>` substituted. Verbatim from §6, so a test that names a
# route names the whole sentence §6.1 owes for it.
# Usage: _u2a_m4 <image> <reason>
_u2a_m4() {
    printf "cannot verify that '%s' matches this cco: %s. Run 'cco build' to re-establish the image's identity." \
        "$1" "$2"
}

# The `<reason>` half, asserted ON ITS VALUE and in place — never on the mere fact
# that M4 fired. §6.1 rules the set OPEN and forbids reusing the nearest existing
# reason for a new route, so every route below states which sentence it owes; a
# route that fires with another route's text is reporting something that did not
# happen, and the M4 frame alone cannot tell the two apart.
# Usage: _u2a_assert_m4_reason <label> <image> <reason> <output>
_u2a_assert_m4_reason() {
    local label="$1" image="$2" reason="$3" out="$4"
    _u2a_assert_m4 "$label" "$image" "$out" || return 1
    _u2a_contains "$out" "$(_u2a_m4 "$image" "$reason")" \
        || { fail "$label: M4's <reason> must be §6.1's, verbatim and in place — expected:"$'\n'"  $(_u2a_m4 "$image" "$reason")"$'\n'"got:"$'\n'"$(_u2a_strip_ansi "$out")"; return 1; }
    return 0
}

# The invariant half of M4, asserted for every unresolvable shape.
# Usage: _u2a_assert_m4 <label> <image> <output>
_u2a_assert_m4() {
    local label="$1" image="$2" out="$3" bad=""
    _u2a_contains "$out" "cannot verify that '$image' matches this cco:" \
        || bad+="  M4 must name the image it could not verify"$'\n'
    _u2a_contains "$out" "Run 'cco build' to re-establish the image's identity." \
        || bad+="  M4 must name the one-command remedy — the warn DECAYS, the first rebuild stamps the label"$'\n'
    [[ -z "$bad" ]] \
        || { fail "$label: M4 is incomplete:"$'\n'"$bad"$'\n'"got:"$'\n'"$(_u2a_strip_ansi "$out")"; return 1; }
    return 0
}

test_u2a_ls3_an_image_with_no_labels_at_all_is_unknown() {
    # Every image built before ID-4 lands — and any `FROM claude-orchestrator:latest`
    # derivation. `.Config.Labels` is an untyped nil, so Go's `index` errors and
    # real docker exits NON-ZERO with nothing on stdout. An unreadable channel is
    # `unknown`, which is a warn.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    export U2A_LABELS_NULL=1

    _u2a_cco "$REPO_ROOT" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-3: an unverifiable image is a warn, NEVER a die — blocking every pre-existing image is 'a system that stops working'; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-3: exactly one warning — not silence (which would be agreement it cannot prove), not two; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    # This shape reaches `unknown` by §6.1 ROW 3, not row 1: the inspect itself
    # failed, so there is no label map to be missing a key from. Its twin
    # (test_u2a_m4_reason_an_unreadable_image_is_named_as_unread) gets there by a
    # different cause — an image this machine does not have — and the two must
    # arrive at the SAME sentence, because the same thing happened: nothing was
    # read. Asserting the reason here is what makes that agreement measured
    # rather than assumed.
    _u2a_assert_m4_reason "§6.1 row 3 (no Labels map ⇒ the read fails)" "claude-orchestrator:latest" \
        "'claude-orchestrator:latest' could not be read (docker image inspect failed)" "$U2A_OUT" || return 1
    return 0
}

test_u2a_ls3_an_image_missing_the_oracle_label_is_unknown() {
    # The gentler shape, and the dangerous one: the image HAS a Labels map, the
    # key is simply absent, so `docker image inspect --format` prints an empty
    # line and exits 0. A reader that compares strings sees "" and can call it
    # agreement — the same false success `docker run`'s rc-0-with-empty-stdout
    # offers for free (LS-1).
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    # A Labels map that carries something else entirely: present, and useless.
    export U2A_LABELS_NULL=0 U2A_LABEL_BUILD_REF="" U2A_LABEL_VERSION=""

    _u2a_cco "$REPO_ROOT" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-3: a missing label is a warn, never a die; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-3: an EMPTY read must not be read as agreement — exactly one warning is owed; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    # §6.1 row 1's sentence, verbatim and IN PLACE — the same strictness the other
    # four routes get. A loose fragment match would pass on a reason that merely
    # appears somewhere in the output; what the row owes is M4's `<reason>` slot.
    _u2a_assert_m4_reason "§6.1 row 1 (label absent)" "claude-orchestrator:latest" \
        "the image carries no cco.build-ref label" "$U2A_OUT" || return 1
    return 0
}

test_u2a_ls3_two_unknown_refs_are_never_agreement() {
    # 🔴 THE trap. `_cco_build_ref` is fail-safe and returns the LITERAL string
    # `unknown`; an image built by a cco that had no git carries the same literal
    # in its label. A naive equality compare then reads `unknown == unknown` as
    # AGREEMENT and says nothing — row 12's false success, verbatim.
    #
    # Reaching it needs a DEVELOPER-tier session whose own ref is unresolvable,
    # which is exactly the worktree shape ADR-0060 A5 made provenance recognise: a
    # `.git` FILE (⇒ provenance `clone`) whose gitdir does not exist (⇒ the ref is
    # `unknown`). Both sides therefore say `unknown`, and the answer must be a
    # warning.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"

    local root="$tmpdir/detached-worktree"
    _u2a_fake_root "$root" "0.6.0" gitfile || return 1

    # Fixture soundness: BOTH sides must really say `unknown`, or the trap is not
    # being sprung and a passing test means nothing.
    local own; own=$(_u2a_build_ref_of "$root")
    assert_equals "unknown" "$own" \
        "fixture broken: this tree's own build ref must be the literal 'unknown' for the trap to exist" || return 1
    export U2A_LABEL_BUILD_REF="unknown"
    _u2a_assert_mock_labels "unknown" "" || return 1

    _u2a_cco "$root" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-3: two unresolvable refs are 'unknown', which is a warn and never a die; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-3: 'unknown' is never equal to anything, INCLUDING itself — a string compare here reports agreement and says nothing at all; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4 "LS-3 (unknown == unknown)" "claude-orchestrator:latest" "$U2A_OUT" || return 1
    return 0
}

# ── §6.1 — M4's `<reason>`, an OPEN set ──────────────────────────────
#
# LS-3 above measures the CLASS: `unknown` is a warn, never silence and never a
# die. What it cannot measure is whether the sentence describes what actually
# happened, and §6.1 was ruled on 2026-09-08 precisely because it did not: the
# message table first wrote `<reason> ∈ {two strings}` over a rule that reaches
# `unknown` by FIVE routes, so three of them would have been reported with a
# sentence that is factually false. ⭐ A named list is a lower bound — the class
# this repo keeps paying for.
#
# Every test below therefore asserts the reason's VALUE, in place, through
# `_u2a_assert_m4_reason`. The M4 frame is identical on all five routes, so a test
# that only asked whether M4 fired would pass on every one of them while the user
# read the wrong cause — and for two of these routes the wrong cause is not a
# nuance: "commit <sha> is not in this repository" tells an operator to go looking
# at his history when the truth is that THIS cco could not say who it is.

test_u2a_m4_reason_an_unreachable_commit_says_so() {
    # §6.1 row 2 — the label names a commit this repository does not have: a force
    # push landed under the image, or the checkout is shallow. Both oracles are
    # present and resolvable; what is missing is the HISTORY the diff would be
    # taken over, so no staleness answer can be computed and `unknown` is the
    # honest one.
    #
    # ⚠ What breaks this test: skipping the reachability check. The path-class diff
    # is then taken over a range whose left side does not exist, `git diff` fails,
    # the changed-path count is zero — and zero baked paths is `agree`, which is
    # SILENCE. The run says nothing at all about an image it cannot place, which is
    # requirement 4's "never report agreement it cannot prove", verbatim.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    export U2A_LABEL_BUILD_REF="main@dead6ee" U2A_LABEL_VERSION="" U2A_LABELS_NULL=0
    _u2a_assert_mock_labels "main@dead6ee" "" || return 1

    # Fixture soundness, both operands: our own ref resolves (or row 5 fires first)
    # and the label's sha really is absent from this repository (or the run reaches
    # the diff and answers a different question).
    local mine; mine=$(_u2a_build_ref_of "$REPO_ROOT")
    [[ -n "$mine" && "$mine" != "unknown" ]] \
        || { fail "fixture broken: this tree's own build ref is '${mine:-<empty>}' — row 2 needs a resolvable one"; return 1; }
    git -C "$REPO_ROOT" cat-file -e 'dead6ee^{commit}' >/dev/null 2>&1 \
        && { fail "fixture broken: 'dead6ee' IS a commit in this repository, so nothing here is unreachable"; return 1; }

    _u2a_cco "$REPO_ROOT" start test-proj
    assert_equals "0" "$U2A_RC" \
        "§6.1 row 2: an unplaceable commit is 'unknown' — a warn, never a die; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "§6.1 row 2: exactly one warning — and never silence, which is what a diff over a range whose left side is missing produces; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4_reason "§6.1 row 2 (commit unreachable)" "claude-orchestrator:latest" \
        "commit dead6ee is not in this repository (rebased, or a shallow clone)" "$U2A_OUT" || return 1
    return 0
}

test_u2a_m4_reason_an_unreadable_image_is_named_as_unread() {
    # §6.1 row 3 — `docker image inspect` failed outright, so NOTHING was read.
    # Reachable exactly because LS-2 keys on the RESOLVED `docker.image`: a project
    # may pin an image this machine has never pulled, and then the read has no
    # label map to be missing a key from. The two states are not the same fact and
    # do not owe the same sentence.
    #
    # ⚠ What breaks this test: reading a FAILED inspect as an answer — i.e. not
    # marking the read unreadable — which collapses row 3 into row 1 and reports
    # "the image carries no cco.build-ref label" about an image that was never
    # read. Exit code and warning count are unchanged by that mutation; only the
    # reason's value moves, which is why this row is asserted on the value.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    local absent="cco-absent-image:9.9.9"
    _u2a_project "$tmpdir" "pinned-proj" "$absent"
    export U2A_ABSENT_IMAGE="$absent"

    # Fixture soundness, both directions: the mock must refuse THIS name and still
    # answer for another. A mock broken outright would satisfy the reason assertion
    # for a reason that has nothing to do with the pin being resolved.
    "$U2A_MOCKBIN/docker" image inspect "$absent" --format '{{index .Config.Labels "cco.version"}}' >/dev/null 2>&1 \
        && { fail "fixture broken: the mock still answers for '$absent', so nothing is unreadable here"; return 1; }
    "$U2A_MOCKBIN/docker" image inspect "some-other-image" --format '{{index .Config.Labels "cco.version"}}' >/dev/null 2>&1 \
        || { fail "fixture broken: the mock refuses EVERY image, so 'this one could not be read' measures the mock"; return 1; }

    _u2a_cco "$REPO_ROOT" start pinned-proj
    assert_equals "0" "$U2A_RC" \
        "§6.1 row 3: an unreadable image is 'unknown', which is a warn — never a die; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "§6.1 row 3: exactly one warning; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4_reason "§6.1 row 3 (inspect failed)" "$absent" \
        "'$absent' could not be read (docker image inspect failed)" "$U2A_OUT" || return 1
    # …and NOT the sentence for a label that is merely missing. That one asserts
    # something about the image's contents, which nobody here has seen.
    _u2a_contains "$U2A_OUT" "the image carries no cco.build-ref label" \
        && { fail "§6.1 row 3: an image that could not be READ must not be reported as an image whose LABEL is absent — the second sentence claims a reading that never happened; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

test_u2a_m4_reason_a_build_ref_label_holding_unknown_says_so() {
    # §6.1 row 4 — the label is PRESENT and holds the literal `unknown`: an image
    # built by a cco that had no git (Appendix A row 5). The image answered; its
    # answer was "I could not say". Reporting that as "carries no label" describes
    # a different image, and reporting it as agreement is row 12's false success.
    #
    # ⚠ What breaks this test: collapsing the literal `unknown` into the absent
    # case (dropping the `unknown` label-state so it takes row 1's arm), or letting
    # it fall through to the commit lookup, which then reports §6.1 row 2 —
    # "commit unknown is not in this repository" — about a commit nobody named.
    # Both leave the exit code and the warning count exactly as they are.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    export U2A_LABEL_BUILD_REF="unknown" U2A_LABEL_VERSION="" U2A_LABELS_NULL=0
    _u2a_assert_mock_labels "unknown" "" || return 1

    # THIS cco's own ref must be resolvable, or the run reaches row 5 instead and
    # the test measures a route it did not mean to.
    local mine; mine=$(_u2a_build_ref_of "$REPO_ROOT")
    [[ -n "$mine" && "$mine" != "unknown" ]] \
        || { fail "fixture broken: this tree's own build ref is '${mine:-<empty>}' — row 4 needs a resolvable one, or row 5 fires first"; return 1; }

    _u2a_cco "$REPO_ROOT" start test-proj
    assert_equals "0" "$U2A_RC" \
        "§6.1 row 4: a label holding the literal 'unknown' is 'unknown' — a warn, never a die; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "§6.1 row 4: exactly one warning — and never SILENCE, which is what comparing the two literals would produce; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4_reason "§6.1 row 4 (label is 'unknown')" "claude-orchestrator:latest" \
        "the image's cco.build-ref label is 'unknown'" "$U2A_OUT" || return 1
    _u2a_contains "$U2A_OUT" "the image carries no cco.build-ref label" \
        && { fail "§6.1 row 4: the label is PRESENT — reporting it as absent misdescribes the image that was read; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

test_u2a_m4_reason_a_version_label_holding_unknown_says_so() {
    # §6.1 row 4 again, on the END-USER tier — and the tier is not a formality: the
    # two tiers reach `unknown` through different arms carrying different sentences,
    # so a test on one measures nothing about the other. Here the naive reading is
    # not silence but a DIE: the literal `unknown` is unequal to any release string,
    # so an image whose builder could not say who it was would BLOCK every start —
    # the false FAILURE again, on an operand that was never an identity.
    #
    # ⚠ What breaks this test: not recognising the literal in a `cco.version`
    # label — the comparison then reads `unknown` as a version, finds it different
    # from this CLI's, and dies with M5 naming "cco unknown" as the builder.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm; npm=$(_u2a_npm_root "$tmpdir")
    _u2a_fake_root "$npm" "0.7.0" npm || return 1
    export U2A_LABEL_VERSION="unknown" U2A_LABEL_BUILD_REF="" U2A_LABELS_NULL=0
    _u2a_assert_mock_labels "" "unknown" || return 1

    # Our own operand resolves: the missing identity is the image's alone, which is
    # what separates this row from LS-3b's pair.
    local own; own=$(_u2a_version_of "$npm")
    assert_equals "0.7.0" "$own" \
        "fixture broken: the fake npm root's version must resolve, or this measures LS-3b instead" || return 1

    : > "$DOCKER_CALL_LOG"
    _u2a_cco "$npm" start test-proj
    assert_equals "0" "$U2A_RC" \
        "§6.1 row 4 (end user): 'unknown' in a label is not a version — comparing it for inequality blocks every start on an image whose builder had no git; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "§6.1 row 4 (end user): exactly one warning; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4_reason "§6.1 row 4 (cco.version is 'unknown')" "claude-orchestrator:latest" \
        "the image's cco.version label is 'unknown'" "$U2A_OUT" || return 1
    _u2a_contains "$U2A_OUT" "was built by cco unknown" \
        && { fail "§6.1 row 4 (end user): M5 named 'cco unknown' as the builder — the label was a confession, not an identity; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

# ── LS-3b — the mirror of LS-3's trap: OUR OWN oracle is the unresolvable one ──
#
# §6.1's last route, and the only one that changes an OUTCOME rather than a
# sentence. LS-3 forbids reading `unknown == unknown` as agreement — a false
# SUCCESS, a guard that never fires. Here the same unresolvability sits on this
# cco's side of the comparison, and the naive reading is a false FAILURE: an empty
# version compared for inequality against a present label is always unequal, so
# the end-user tier `die`s on EVERY start until the package metadata is repaired.
# LS-5's row 4 already ruled the behaviour — "Either / any / unresolvable ⇒ warn
# M4, never die, never silence"; §6.1's last row is what makes that rule reachable
# in the text.

test_u2a_ls3b_an_unresolvable_own_version_warns_instead_of_dying() {
    # §7's LS-3b row. The end-user tier, with `_cco_version` forced empty by one of
    # the three routes §6.1 names: a `package.json` with no `.version` key. (The
    # other two — no `package.json`, no `jq` — reach the same producer's same empty
    # answer; this one is the one a fixture can create without removing a binary
    # from PATH.)
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm; npm=$(_u2a_npm_root "$tmpdir")
    _u2a_enduser_fixture "$tmpdir" || return 1

    # ⚠ POSITIVE CONTROL, and it is load-bearing in the direction the neutralisation
    # cannot reach. The mutation named above proves the guard is doing work; this
    # proves the PATH it guards is live. They are different hazards and this row is
    # where they diverge: the failure LS-3b prevents is a guard that fires on
    # EVERYTHING, and its mirror is a guard that fires on nothing — a classifier
    # that never reaches the end-user version comparison at all answers "one warn,
    # exit 0" too, and renders identically to a correct one. So the same fixture,
    # with its `.version` present, must reach the comparison and DIE — and the
    # assertion is on M5's text, because an exit code alone does not say WHICH
    # comparison produced it.
    _u2a_cco "$npm" start test-proj
    [[ "$U2A_RC" -eq 1 ]] \
        || { fail "control: this fixture must die while the CLI version resolves (LS-5a), or 'unresolvable ⇒ no die' measures nothing; got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    _u2a_contains "$U2A_OUT" "was built by cco 0.6.0, but this cco is $U2A_CLI_VERSION." \
        || { fail "control: the die must be M5's — the version comparison actually performed, with BOTH operands. An exit 1 from anywhere else would let the measurement below pass on a path that never compares anything; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }

    # Now remove ONLY this cco's own answer. The image side is untouched: its
    # `cco.version` label still reads 0.6.0, so a comparison still has one operand
    # and the inequality is still true — which is exactly the trap.
    printf '{ "name": "@claude-orchestrator/cco" }\n' > "$npm/package.json"
    local own; own=$(_u2a_version_of "$npm")
    assert_equals "" "$own" \
        "fixture broken: _cco_version must produce NOTHING for a package.json with no .version key, or this route is not being exercised" || return 1
    _u2a_assert_mock_labels "" "0.6.0" || return 1

    : > "$DOCKER_CALL_LOG"
    _u2a_cco "$npm" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-3b: an unresolvable OWN version is 'unknown' — a warn, exit 0. A die here is a false FAILURE that fires on every start until the package metadata is repaired; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-3b: exactly one warning; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4_reason "LS-3b (own version unresolvable)" "claude-orchestrator:latest" \
        "this cco cannot resolve its own version" "$U2A_OUT" || return 1
    # M5 must be nowhere: the comparison was never made, so nothing was proven to
    # diverge. A guard that reports a divergence it did not measure is the mirror
    # of one that reports an agreement it did not measure.
    _u2a_contains "$U2A_OUT" "was built by cco 0.6.0" \
        && { fail "LS-3b: M5 fired on a comparison with an empty operand — the false FAILURE §6.1's last row exists to forbid; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

test_u2a_ls3b_an_unresolvable_own_build_ref_is_the_developer_twin() {
    # LS-3b's developer-tier twin. `_cco_build_ref` is fail-safe and answers the
    # literal `unknown` (a worktree whose gitdir has gone; git absent from PATH),
    # and the image's label here is a perfectly good ref — so the missing operand
    # is unambiguously OURS.
    #
    # ⚠ What breaks this test, and it moves NEITHER the exit code NOR the warning
    # count: dropping the own-ref guard. The run then takes the label's sha to the
    # commit lookup, which fails (the tree's `.git` points nowhere by then) and
    # reports §6.1 row 2 — "commit <sha> is not in this repository (rebased, or a
    # shallow clone)". Still a warn, still exit 0, and factually false about what
    # happened: it sends the operator to inspect a history when the truth is that
    # this cco could not state its own identity. Only the reason's VALUE separates
    # the two. And what breaks the CONTROL is the mirror of that — a classifier
    # that answers `unknown` without ever comparing — which no neutralisation of
    # the guard itself can reach.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"

    # One tree, built so the developer comparison has BOTH operands and something
    # real to say: the label names commit A, HEAD is A plus a commit touching a
    # baked path. The image's side is resolvable throughout — that is the whole
    # difference from LS-3's `unknown == unknown` test, which has no resolvable
    # operand at all.
    local root="$tmpdir/devclone" ref_a
    _u2a_ls4_root "$root" "lib/colors.sh" || return 1
    ref_a="$U2A_LABEL_REF"

    # ⚠ POSITIVE CONTROL, the end-user twin's own (see there for why it is owed):
    # with this tree's ref resolvable the classifier runs to its TERMINAL answer,
    # M3, naming the label's ref and the baked path that moved. Without this half,
    # the "exactly one warn, exit 0" below is satisfied just as well by a
    # classifier that never reaches the comparison — the mirror hazard, and it
    # renders identically.
    _u2a_cco "$root" start test-proj
    [[ "$U2A_RC" -eq 0 ]] \
        || { fail "control: the developer tier is a warn, never a refusal; got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    _u2a_contains "$U2A_OUT" "was built from $ref_a, and this cco tree has changed 1 baked path" \
        || { fail "control: with both refs resolvable the run must reach M3 — the developer comparison actually performed. A classifier that stopped short would answer 'unknown' here and make the measurement below vacuous; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }

    # Now remove ONLY this cco's own oracle, on the SAME tree and with the image's
    # label untouched: the `.git` directory becomes the worktree shape (a `.git`
    # FILE whose gitdir does not exist), so provenance stays `clone` — still the
    # developer tier — and the ref stops resolving.
    _u2a_detach_git "$root"
    local own; own=$(_u2a_build_ref_of "$root")
    assert_equals "unknown" "$own" \
        "fixture broken: detaching the git dir must make this tree's own build ref unresolvable, or the twin does not exist" || return 1
    _u2a_assert_mock_labels "$ref_a" "" || return 1

    _u2a_cco "$root" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-3b (developer): an unresolvable own build ref is a warn, never a die; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-3b (developer): exactly one warning; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_m4_reason "LS-3b (own build ref unresolvable)" "claude-orchestrator:latest" \
        "this cco cannot resolve its own build ref" "$U2A_OUT" || return 1
    _u2a_contains "$U2A_OUT" "is not in this repository" \
        && { fail "LS-3b (developer): the label's commit was never looked up — reporting it as unreachable blames the repository for this cco's own missing identity; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    # M3 must be gone. It fired one run ago on this very tree, so its absence here
    # is a measurement and not an accident of the fixture: a divergence reported
    # from a comparison with a missing operand is the developer-tier form of the
    # same false claim M5 makes on the other tier.
    _u2a_contains "$U2A_OUT" "was built from $ref_a" \
        && { fail "LS-3b (developer): M3 fired while this cco could not state its own ref — the comparison it reports was never made; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

# ── LS-4 — the staleness predicate is a PATH-CLASS diff, not ref equality ──
#
# GC-3 ruled (B) because (A) was measured wrong on the very machine the analysis
# was written on: `claude-orchestrator:latest` was eight commits behind HEAD and
# the whole delta was three documentation files, none of which enters the image.
# A ref comparison would have said "diverged" and owed a rebuild that was not owed
# — and it fires after EVERY commit, which trains the operator to ignore it.
#
# A path BAKES iff a `COPY` source in the Dockerfile covers it. Unmatched ⇒ bakes
# ⇒ report: the classifier is a lower bound on SILENCE, never on reporting.

# Build a fake REPO_ROOT whose HEAD is one commit ahead of the commit the image's
# label will name, with that commit touching exactly <rel-path>, and EXPORT that
# first commit's build ref as the label the image carries. The value is read from
# the same producer the code calls, never composed by hand.
#
# ⚠ Called, never substituted — same reason as `_u2a_enduser_fixture`: it exports.
# It publishes the ref as U2A_LABEL_REF as well, for the messages that name it.
# Usage: _u2a_ls4_root <dir> <rel-path>
_u2a_ls4_root() {
    local dir="$1" rel="$2"
    _u2a_fake_root "$dir" "0.6.0" clone || return 1
    U2A_LABEL_REF=$(_u2a_build_ref_of "$dir")
    [[ -n "$U2A_LABEL_REF" && "$U2A_LABEL_REF" != "unknown" ]] \
        || { fail "fixture broken: the fake root's first commit has no resolvable build ref (got '${U2A_LABEL_REF:-<empty>}')"; return 1; }
    _u2a_ls4_commit "$dir" "$rel"
    export U2A_LABEL_BUILD_REF="$U2A_LABEL_REF" U2A_LABEL_VERSION="" U2A_LABELS_NULL=0
    _u2a_assert_mock_labels "$U2A_LABEL_REF" "" || return 1
    return 0
}

# Add one commit to <dir> touching exactly <rel-path>.
# Usage: _u2a_ls4_commit <dir> <rel-path>
_u2a_ls4_commit() {
    local dir="$1" rel="$2"
    mkdir -p "$(dirname "$dir/$rel")"
    printf '\n# u2a: a change to %s\n' "$rel" >> "$dir/$rel"
    git -C "$dir" add -A >/dev/null 2>&1 || true
    git -C "$dir" -c user.name=u2a -c user.email=u2a@example.com \
        commit -q -m "u2a: touch $rel" >/dev/null 2>&1 || true
    return 0
}

test_u2a_ls4a_a_docs_only_delta_is_silent() {
    # LS-4a. `docs/maintainers/**` is not COPYed, so a commit that touches only it
    # changes no byte of the image. No rebuild is owed and cco says NOTHING AT ALL.
    #
    # ⚠ Silence is only evidence if this binary can speak, so the same tree gets a
    # `lib/` commit at the end and must then warn. Without that half, a classifier
    # that never fires passes this test.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"

    local root="$tmpdir/devclone" ref_a
    _u2a_ls4_root "$root" "docs/maintainers/handoff.md" || return 1
    ref_a="$U2A_LABEL_REF"

    # Fixture soundness: the two refs really do DIFFER, so a ref-equality predicate
    # would fire here — which is precisely the false alarm LS-4a forbids.
    local head_ref; head_ref=$(_u2a_build_ref_of "$root")
    [[ "$head_ref" != "$ref_a" ]] \
        || { fail "fixture broken: HEAD did not move, so 'no false alarm' measures nothing"; return 1; }

    _u2a_cco "$root" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-4a: a documentation-only delta owes no rebuild and must not fail the launch; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_assert_no_gate_warning "LS-4a (docs-only delta)" "$U2A_OUT" || return 1
    _u2a_contains "$U2A_OUT" "was built from" \
        && { fail "LS-4a: a docs-only delta must produce NO divergence message — a ref-equality predicate fires a false alarm on the very tree this design was written on; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }

    # …and the same tree, one baked commit later, must speak.
    _u2a_ls4_commit "$root" "lib/colors.sh"
    _u2a_cco "$root" start test-proj
    [[ "$(_u2a_warn_total "$U2A_OUT")" -ge 1 ]] \
        || { fail "precondition: the same tree must WARN once a baked path changes, or LS-4a's silence is just a mute classifier; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    return 0
}

test_u2a_ls4b_a_baked_path_delta_warns_once() {
    # LS-4b — the case that motivated the whole design: the session is about to run
    # an orchestrator that is not the operator's checkout. `lib/` is COPYed, so the
    # delta is real. It is a `warn`, which under ADR-0059 D1/D20 renders at the
    # pause and escalates it — CT2/CT3/CT4 stay one keystroke away.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"

    local root="$tmpdir/devclone" ref_a
    _u2a_ls4_root "$root" "lib/colors.sh" || return 1
    ref_a="$U2A_LABEL_REF"

    _u2a_cco "$root" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-4b: the developer tier is a warn, never a refusal — CT1/CT3 must not become --force workflows; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-4b: exactly one warning for one divergence; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # M3, in two contiguous halves. The split is at `<n> baked path(s)` and only
    # there: §6 writes the plural as `path(s)` and does not say whether the render
    # inflects it, so everything around that one token is pinned and the token
    # itself is left to the implementation.
    local bad=""
    _u2a_contains "$U2A_OUT" "the image 'claude-orchestrator:latest' was built from $ref_a, and this cco tree has changed 1 baked path" \
        || bad+="  M3 must name the image, the ref it was built from, and HOW MANY baked paths moved"$'\n'
    _u2a_contains "$U2A_OUT" "since then (e.g. lib/colors.sh). This session runs the image's cco, not your checkout. Run 'cco build' to rebuild it." \
        || bad+="  M3 must name an example path, say what the session will actually run, and give the remedy"$'\n'
    [[ -z "$bad" ]] \
        || fail "LS-4b/M3 is incomplete:"$'\n'"$bad"$'\n'"got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

test_u2a_ls4c_baked_paths_covers_every_dockerfile_copy_source() {
    # LS-4c. The classifier is DERIVED from the Dockerfile, not hand-kept, and this
    # lint is what keeps that true: add `COPY scripts/ …` without updating
    # `_cco_baked_paths()` and a real divergence goes unreported forever.
    #
    # 🔴 EVERY SOURCE ARGUMENT, not the first (U2a-D1, ruled 2026-09-07). The rule's
    # first form read "every `COPY <src>` FIRST argument"; measured,
    # `COPY proxy/go.mod proxy/go.sum* ./` and `COPY changelog.yml package.json
    # /opt/cco/` each carry a SECOND source a first-argument reader never sees.
    # Both are covered today, so such a lint passes while being narrower than what
    # it declares — the exact class this row exists to forbid. It is asserted here
    # by construction: the parser takes all args but the last.
    local declared f
    declared=$(
        source "$REPO_ROOT/lib/colors.sh"
        source "$REPO_ROOT/lib/utils.sh"
        source "$REPO_ROOT/lib/paths.sh"
        [[ -f "$REPO_ROOT/lib/dev.sh" ]] && source "$REPO_ROOT/lib/dev.sh"
        source "$REPO_ROOT/lib/cmd-build.sh"
        declare -F _cco_baked_paths >/dev/null || exit 7
        _cco_baked_paths
    ) || {
        fail "LS-4c: _cco_baked_paths() is not defined anywhere in lib/ — the staleness predicate has no declared bake set, so nothing can be kept honest against the Dockerfile"
        return 1
    }
    [[ -n "$declared" ]] \
        || fail "LS-4c: _cco_baked_paths() declared nothing — an empty bake set makes every delta docs-only and silences the whole rule" || return 1

    # Every COPY source in the Dockerfile must be covered.
    local uncovered="" line args n i src p covered
    while IFS= read -r line; do
        case "$line" in *--from=*) continue ;; esac     # stage copies bake no repo path
        line=${line#"${line%%[![:space:]]*}"}           # ltrim
        line=${line#COPY }
        # shellcheck disable=SC2206
        args=( $line )
        n=${#args[@]}
        [[ $n -ge 2 ]] || continue
        for (( i = 0; i < n - 1; i++ )); do             # all but the destination
            src="${args[$i]}"
            case "$src" in --*) continue ;; esac        # --chown=… and friends
            covered=false
            for p in $declared; do
                p="${p%/}"
                local s="${src%\*}"; s="${s%/}"
                if [[ "$s" == "$p" || "$s" == "$p"/* ]]; then covered=true; break; fi
            done
            $covered || uncovered+="  COPY source '$src' is baked but no declared prefix covers it"$'\n'
        done
    done < <(grep -E '^[[:space:]]*COPY[[:space:]]' "$REPO_ROOT/Dockerfile")

    [[ -z "$uncovered" ]] \
        || fail "LS-4c: the bake classifier is NARROWER than the Dockerfile — a change to these paths would be reported as docs-only:"$'\n'"$uncovered"$'\n'"declared: $(printf '%s ' $declared)" || return 1

    # …and the reverse: a declared prefix that names nothing in the Dockerfile is a
    # stale entry that makes a no-bake delta report as a divergence.
    #
    # The `Dockerfile` itself is exempt: it is baked by construction (a change to it
    # changes the image) and it does not COPY itself, so it can never appear.
    local orphan=""
    for p in $declared; do
        [[ "${p%/}" == "Dockerfile" ]] && continue
        grep -qFe "${p%/}" "$REPO_ROOT/Dockerfile" \
            || orphan+="  declared prefix '$p' appears nowhere in the Dockerfile"$'\n'
    done
    [[ -z "$orphan" ]] \
        || fail "LS-4c: the bake classifier declares paths the Dockerfile does not carry:"$'\n'"$orphan" || return 1
    return 0
}

# ── LS-5 / LS-6 — the two-tier remedy ────────────────────────────────
#
# Two audiences, two oracles, and each is the one that DISCRIMINATES for its
# audience: `cco.build-ref` is fine-grained and structurally uncomputable for an
# end user (no `.git`); `cco.version` is coarse — npm 0.6.0 and clone 0.6.0 are the
# same string — which is exactly right for someone who only ever moves between
# releases and useless for someone who moves between commits. The two-tier shape
# is therefore MECHANICALLY necessary, not a policy preference.
#
# `die` (exit 1), not `refuse` (exit 2): exit 2 is reserved for the access-boundary
# class (ADR-0043), and a divergence refusal is not an access decision.

# The end-user fixture, shared by LS-5a, LS-5b, LS-6 and LS-7: an npm-installed cco
# at 0.7.0 facing an image stamped 0.6.0, with NO build-ref label — so the two
# tiers are handed the IDENTICAL image and differ only in provenance.
#
# ⚠ It must be CALLED, never substituted. An `export` inside `$( )` lives and dies
# in that subshell: a fixture that set its labels there would hand every test an
# unlabelled image, every tier would answer `unknown`, and the two tests that must
# differ would agree — for a reason that has nothing to do with the code. Sets
# U2A_CLI_VERSION instead of echoing.
# Usage: _u2a_enduser_fixture <tmpdir>
_u2a_enduser_fixture() {
    local tmpdir="$1" npm
    npm=$(_u2a_npm_root "$tmpdir")
    _u2a_fake_root "$npm" "0.7.0" npm || return 1
    U2A_CLI_VERSION=$(_u2a_version_of "$npm")
    [[ "$U2A_CLI_VERSION" == "0.7.0" ]] \
        || { fail "fixture broken: the fake npm root reports version '$U2A_CLI_VERSION', not 0.7.0"; return 1; }
    export U2A_LABEL_VERSION="0.6.0" U2A_LABEL_BUILD_REF="" U2A_LABELS_NULL=0
    _u2a_assert_mock_labels "" "0.6.0" || return 1
    return 0
}

# Ask the docker mock the question the code asks, and check what comes back. This
# is the fixture's own negative control: every label assertion below is a claim
# about what the READ returns, and a mock that answers differently from what the
# test declared would make the whole file measure itself.
# Usage: _u2a_assert_mock_labels <expected-build-ref> <expected-version>
_u2a_assert_mock_labels() {
    local want_ref="$1" want_ver="$2" got_ref got_ver
    got_ref=$("$U2A_MOCKBIN/docker" image inspect x --format '{{index .Config.Labels "cco.build-ref"}}' 2>/dev/null || true)
    got_ver=$("$U2A_MOCKBIN/docker" image inspect x --format '{{index .Config.Labels "cco.version"}}' 2>/dev/null || true)
    assert_equals "$want_ref" "$got_ref" "fixture broken: the docker mock reports the wrong cco.build-ref" || return 1
    assert_equals "$want_ver" "$got_ver" "fixture broken: the docker mock reports the wrong cco.version" || return 1
    return 0
}

test_u2a_ls5a_end_user_version_divergence_dies_naming_force() {
    # F3: `npm i -g @claude-orchestrator/cco@0.7.0`, then `cco start`. The user's
    # sessions would silently run an orchestrator a release behind, on a machine
    # with no checkout to inspect. GC-1 option (B) — one warn for everyone — was
    # rejected for exactly this: a non-interactive end-user start would pass
    # silently, which is the case the roadmap says to block.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm cli
    npm=$(_u2a_npm_root "$tmpdir")
    _u2a_enduser_fixture "$tmpdir" || return 1
    cli="$U2A_CLI_VERSION"

    _u2a_cco "$npm" start test-proj
    assert_equals "1" "$U2A_RC" \
        "LS-5a: the end-user tier must DIE (exit 1, not 2 — a divergence is not an access decision). Downgraded to a warn, 'a divergent session should be blocked' is decorative; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_docker_composed \
        && { fail "LS-5a: the session was STARTED despite the die — the refusal must land before the container:"$'\n'"$(cat "$DOCKER_CALL_LOG")"; return 1; }

    local bad=""
    _u2a_contains "$U2A_OUT" "the image 'claude-orchestrator:latest' was built by cco 0.6.0, but this cco is $cli." \
        || bad+="  M5 must name BOTH versions — the image's and this CLI's"$'\n'
    _u2a_contains "$U2A_OUT" "A session started now would run the older orchestrator inside the container." \
        || bad+="  M5 must say what would actually happen, not merely that something differs"$'\n'
    _u2a_contains "$U2A_OUT" "Run 'cco build' to rebuild the image, or 'cco start test-proj --force' to start anyway." \
        || bad+="  M5 must name BOTH ways forward, and the --force one must be executable as printed (the project name, not a placeholder)"$'\n'
    [[ -z "$bad" ]] \
        || fail "LS-5a/M5 is incomplete:"$'\n'"$bad"$'\n'"got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

test_u2a_ls5b_the_same_divergence_on_a_clone_does_not_die() {
    # LS-5b, the twin of LS-5a: the IDENTICAL image, the identical version
    # divergence, and only the provenance differs. Applying the `die` to both tiers
    # turns CT1 and CT3 into `--force` workflows — the shape ADR-0060 D7 explicitly
    # declined, and the shape that would have made FI-85's closure impossible,
    # since that closure REQUIRED a mixed CLI × image combination to be runnable.
    #
    # The image carries no build-ref, so the developer tier's own oracle is
    # unresolvable and the honest answer is M4 — a warning. What is load-bearing
    # here is that the exit is 0 and no `die` fired.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    _u2a_enduser_fixture "$tmpdir" || return 1   # the same labels, the same divergence

    local clone="$tmpdir/devclone"
    _u2a_fake_root "$clone" "0.7.0" clone || return 1

    _u2a_cco "$clone" start test-proj
    assert_equals "0" "$U2A_RC" \
        "LS-5b: a clone facing the SAME image must not be blocked — the developer's oracle is the build ref, and a version delta alone is not his answer; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "was built by cco 0.6.0" \
        && { fail "LS-5b: the end-user message must not reach the developer tier — the version oracle does not discriminate for someone who moves between commits; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    [[ "$(_u2a_warn_total "$U2A_OUT")" -ge 1 ]] \
        || fail "LS-5b: the image's build ref is unresolvable, so the run owes an 'unknown' warning (M4) — silence here would be agreement it cannot prove; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

test_u2a_ls6_assume_yes_does_not_swallow_the_end_user_die() {
    # LS-6. `CCO_ASSUME_YES` ANSWERS A PROMPT; it does not grant force. If the gate
    # let it through, GC-1 option (B)'s named hole reappears verbatim: the
    # non-interactive end-user start passes silently.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm; npm=$(_u2a_npm_root "$tmpdir")
    _u2a_enduser_fixture "$tmpdir" || return 1

    export CCO_ASSUME_YES=1
    _u2a_cco "$npm" start test-proj
    assert_equals "1" "$U2A_RC" \
        "LS-6: CCO_ASSUME_YES=1 answered a question nobody asked — the die is not a prompt and must survive it; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_docker_composed \
        && { fail "LS-6: the session started under CCO_ASSUME_YES=1 — the exact hole GC-1 option (B) was rejected for:"$'\n'"$(cat "$DOCKER_CALL_LOG")"; return 1; }
    return 0
}

test_u2a_ls6_force_is_the_escape_and_announces_itself() {
    # The other half of LS-6: `--force` IS the escape, and it emits M6 — a `note`,
    # so the override is visible in the pause list rather than silent. A `--force`
    # that says nothing is indistinguishable from a guard that never fired.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm cli
    npm=$(_u2a_npm_root "$tmpdir")
    _u2a_enduser_fixture "$tmpdir" || return 1
    cli="$U2A_CLI_VERSION"

    # Precondition: without --force this same invocation dies. Otherwise "--force
    # proceeds" is a statement about a guard that was never there.
    _u2a_cco "$npm" start test-proj
    [[ "$U2A_RC" -eq 1 ]] \
        || { fail "precondition: the un-forced start must die (LS-5a), or --force overrides nothing; got rc=$U2A_RC"; return 1; }

    : > "$DOCKER_CALL_LOG"
    _u2a_cco "$npm" start test-proj --force
    assert_equals "0" "$U2A_RC" \
        "LS-6: --force is the ONE escape and must proceed; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "--force: starting on an image built by cco 0.6.0 while this cco is $cli." \
        || fail "LS-6/M6: the override must announce itself with both versions, got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    # M6 is a `note`, not a `warn`: it explains an accepted divergence the user
    # just chose. Counting it as a warning would gate the launch the user forced.
    assert_equals "0" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-6/M6 is a note (§6), not a warn — a forced start must not then be gated on the thing that was forced; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

# ── LS-2b + LS-7 — the twin verb, and the inspection path ────────────

test_u2a_ls2b_cco_new_carries_the_same_divergence_outcome() {
    # §7's LS-2b row. D9's rule, learned by amendment: two copies is how the twin
    # verb keeps the defect. `cco new` reaches the same launch with the same image
    # and must reach the same answer — a helper called only from `cmd_start`
    # leaves `cco new` silent, and an end user starting a temporary session on a
    # release-old orchestrator is the same incident with a different verb.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm cli
    npm=$(_u2a_npm_root "$tmpdir")
    _u2a_enduser_fixture "$tmpdir" || return 1
    cli="$U2A_CLI_VERSION"

    # Precondition: the sibling verb DOES die on this fixture. Without it, "cco new
    # dies too" would be a claim about a policy that exists nowhere.
    _u2a_cco "$npm" start test-proj
    [[ "$U2A_RC" -eq 1 ]] \
        || { fail "precondition: 'cco start' must die on this fixture (LS-5a) before 'cco new' can be asked to match it; got rc=$U2A_RC"; return 1; }

    : > "$DOCKER_CALL_LOG"
    _u2a_cco "$npm" new --repo "$CCO_DUMMY_REPO" --name u2a-tmp
    assert_equals "1" "$U2A_RC" \
        "LS-2b: 'cco new' must reach the same outcome as 'cco start' — one helper, called from both; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_docker_composed \
        && { fail "LS-2b: 'cco new' launched a session on a divergent image — the twin verb kept the defect:"$'\n'"$(cat "$DOCKER_CALL_LOG")"; return 1; }
    _u2a_contains "$U2A_OUT" "was built by cco 0.6.0, but this cco is $cli." \
        || fail "LS-2b: 'cco new' must render the SAME message (M5), not a variant of its own; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

test_u2a_ls7_dry_run_evaluates_without_gating() {
    # §5's LS-7 (ADR-0059 D8): `--dry-run` EVALUATES and PRINTS, and does not gate.
    # The inspection path must not be more interactive than the real one — and the
    # divergence is precisely what an inspection is for, so printing nothing would
    # be the worse half of the two ways to get this wrong.
    #
    # Driven on a real terminal, because "does not gate" is unobservable without
    # one: with no tty every pause already takes its silent branch and the
    # assertion would hold for free.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"

    local root="$tmpdir/devclone" ref_a
    _u2a_ls4_root "$root" "lib/colors.sh" || return 1
    ref_a="$U2A_LABEL_REF"

    if ! _u2a_pty "$tmpdir" "[S/a]" "a" -- bash "$root/bin/cco" start test-proj --dry-run; then
        echo "NOT MEASURED (python3 absent): LS-7's dry-run non-gating"
        return 0
    fi
    [[ "$U2A_RC" != "124" ]] \
        || fail "LS-7: the dry-run blocked for 30s — an inspection must never wait for an answer. Transcript:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_equals "0" "$U2A_RC" \
        "LS-7: the dry-run must exit 0; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    _u2a_contains "$U2A_OUT" "[S/a]" \
        && { fail "LS-7: the inspection path must not gate (D8) — it asked a question the real run's own gate already owns; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }
    _u2a_contains "$U2A_OUT" "was built from $ref_a" \
        || fail "LS-7: --dry-run must still EVALUATE and PRINT the divergence — an inspection that hides the one thing being inspected is worse than one that asks; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    return 0
}

# The dump directory a `--dry-run --dump` announces, read back out of its own
# output — the same line tests/helpers.sh' run_cco parses, asked of the transcript
# a fake-root run produces.
# Usage: _u2a_dump_dir <output>
_u2a_dump_dir() {
    _u2a_strip_ansi "${1:-}" | sed -n 's|.*Generated files available at: \(.*\)/|\1|p' | tail -1
}

test_u2a_ls7b_dry_run_on_the_end_user_tier_still_prints_the_compose() {
    # §7's LS-7b row, ruled 2026-09-08 at U2a's implementation gate. §5's LS-7 was
    # written against the interactive pause and left the `die` unstated; the ruling
    # settles it — under `--dry-run` the end-user tier emits M5's VERBATIM text as
    # a `warn` and the run continues (exit 0), while the real launch still dies.
    #
    # ⚠ The existing dry-run test drives the DEVELOPER tier, which never dies, so
    # it cannot see this rule at all: its exit 0 is free. This one is the end-user
    # tier, where exit 0 has to be won.
    #
    # 🔴 The clause that discriminates is the LAST one. An exit-code-only test
    # passes if the `die` is merely moved later — and the harm the ruling names is
    # not the exit code, it is that the identity check sits ~1200 lines before the
    # compose is generated, so a die there leaves the inspection with NO OUTPUT AT
    # ALL, for exactly the end user with a stale image who has most reason to look.
    # So the compose itself is asserted, not the status of the run that made it.
    #
    # ⚠ What breaks this test: letting the `die` run on the `--dry-run` path
    # (enforcement not turned off for an inspection) — exit 1 and no compose. And,
    # independently of the exit code: returning from the dry-run as soon as a
    # divergence is found, which keeps exit 0 and the warning and produces no
    # compose. The last assertion is the only one that fails on the second.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    _u2a_project "$tmpdir" "test-proj"
    local npm cli
    npm=$(_u2a_npm_root "$tmpdir")
    _u2a_enduser_fixture "$tmpdir" || return 1
    cli="$U2A_CLI_VERSION"

    # ⚠ CONTROL: the REAL launch dies on this very fixture. "--dry-run exits 0" is
    # otherwise a statement about a gate that was never there — and this is the one
    # half of the ruling that must stay true (`--force` remains the only escape;
    # a dry-run launches nothing, so it cannot start a session on a divergent image).
    _u2a_cco "$npm" start test-proj
    [[ "$U2A_RC" -eq 1 ]] \
        || { fail "control: the real 'cco start' must die on this fixture (LS-5a), or the dry-run's exemption exempts nothing; got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")"; return 1; }

    : > "$DOCKER_CALL_LOG"
    _u2a_cco "$npm" start test-proj --dry-run --dump
    assert_equals "0" "$U2A_RC" \
        "LS-7b: the inspection path must not die — the divergence is precisely what the inspection is for; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # M5's text, VERBATIM and whole: the ruling changes the level and the exit
    # code, and nothing else. A dry-run that paraphrased would be describing a
    # different session from the one the real start refuses.
    _u2a_contains "$U2A_OUT" "the image 'claude-orchestrator:latest' was built by cco 0.6.0, but this cco is $cli. A session started now would run the older orchestrator inside the container. Run 'cco build' to rebuild the image, or 'cco start test-proj --force' to start anyway." \
        || fail "LS-7b: --dry-run must emit M5's text verbatim — the same fact the real launch refuses on; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    # …and at level `warn`. Level is the other half of the ruling: a `note` would
    # put the one thing being inspected below the threshold the reader scans.
    assert_equals "1" "$(_u2a_warn_total "$U2A_OUT")" \
        "LS-7b: M5 under --dry-run is a WARN, and exactly one; got:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    # Nothing was launched. That is what makes exit 0 safe here, and it is the
    # reason `--force` is untouched as the only escape.
    _u2a_docker_composed \
        && { fail "LS-7b: an inspection must launch nothing — a dry-run that reaches 'docker compose' has started a session on a divergent image:"$'\n'"$(cat "$DOCKER_CALL_LOG")"; return 1; }

    # 🔴 The compose is still produced. This is the assertion the row exists for.
    local dump; dump=$(_u2a_dump_dir "$U2A_OUT")
    [[ -n "$dump" ]] \
        || fail "LS-7b: the dry-run announced no generated files at all — the die's harm, verbatim: the inspection returns only the error:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1
    assert_valid_compose "$dump/.cco/docker-compose.yml" || return 1
    assert_file_contains "$dump/.cco/docker-compose.yml" "image: claude-orchestrator:latest" \
        || return 1
    return 0
}

# ═══════════════════════════════════════════════════════════════════════
# P0 — the announcement, under the gate U2a puts around it
# ═══════════════════════════════════════════════════════════════════════
#
# P0 itself landed with U1 and is measured in tests/test_build.sh. What changes
# here is its CONTEXT: cmd_build now arms a warn capture and pauses. The line has
# to survive that — it is the one line that says WHICH TREE is about to be baked,
# and on the day of FI-86 it is what would have shown the maintainer
# `/usr/local/lib/node_modules/@claude-orchestrator/cco` instead of the clone he
# was standing in. A capture that swallowed it, or a gate that pushed it past the
# build, would remove exactly the fact the gate is asking about.

test_u2a_p0_announcement_survives_the_build_gate() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _u2a_env "$tmpdir"
    export U2A_LABEL_BUILD_REF="main@dead6ee"
    export CCO_IMAGE_NAME="cco-p0-under-gate:test"

    local ref; ref=$(_u2a_build_ref_of "$REPO_ROOT")
    [[ -n "$ref" ]] || fail "fixture broken: _cco_build_ref produced nothing" || return 1

    _u2a_cco "$REPO_ROOT" build
    [[ "$U2A_RC" -eq 0 ]] \
        || fail "P0: the gate must not change a confirmed build's outcome, got rc=$U2A_RC:"$'\n'"$(_u2a_strip_ansi "$U2A_OUT")" || return 1

    local plain; plain=$(_u2a_strip_ansi "$U2A_OUT")
    local m0_ln db_ln hit
    hit=$(printf '%s\n' "$plain" | grep -n -- "Building '" | head -1 || true)
    [[ -n "$hit" ]] \
        || fail "P0: the build announcement is gone. It is level \`info\`, which the capture does not record — if it vanished, something is now swallowing it:"$'\n'"$plain" || return 1
    m0_ln=${hit%%:*}
    local m0_line=${hit#*:}

    local bad=""
    case "$m0_line" in *"'cco-p0-under-gate:test'"*) : ;; *) bad+="  M0 must name the image"$'\n' ;; esac
    case "$m0_line" in *"from $ref"*) : ;; *) bad+="  M0 must name the build ref ($ref)"$'\n' ;; esac
    case "$m0_line" in *"($REPO_ROOT)"*) : ;; *) bad+="  M0 must name REPO_ROOT ($REPO_ROOT) — the tree actually baked"$'\n' ;; esac
    [[ -z "$bad" ]] \
        || fail "P0/M0 is incomplete under the gate:"$'\n'"$bad"$'\n'"got: $m0_line" || return 1

    hit=$(printf '%s\n' "$plain" | grep -n -- "U2A_DOCKER_BUILD_INVOKED" | head -1 || true)
    [[ -n "$hit" ]] \
        || fail "fixture broken: the mock docker was never asked to build, so ordering measures nothing" || return 1
    db_ln=${hit%%:*}
    [[ $m0_ln -lt $db_ln ]] \
        || fail "P0: the announcement must still precede 'docker build' (line $m0_ln vs $db_ln) once the gate is armed — after it, the user learns which tree was baked only once it already was" || return 1
    return 0
}
