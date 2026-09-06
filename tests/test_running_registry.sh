#!/usr/bin/env bash
# tests/test_running_registry.sh — session running registry (ADR-0045, refined by
# ADR-0047). Unit-level coverage of the STATE `running/` markers + reconciliation +
# the tri-state _cco_session_status (B4), exercised by sourcing the helpers directly
# and controlling the environment (context + a docker stub).
#
# Covered:
#   - mark/unmark create + remove the per-session marker (host writer)
#   - _cco_session_status host branch = docker-authoritative (running/stopped)
#   - _cco_session_status in-container branch = registry read; absent registry → unknown (B4)
#   - _cco_running_reconcile prunes markers with no live container, keeps live ones
#   - no-`cco stop` exit → the next reconciliation reaps the stale marker (B-DF3)
#   - reconcile is a no-op in-container (no full docker)

# Source the helpers (+ deps) into the test subshell.
_rr_source() {
    source "$REPO_ROOT/lib/colors.sh"
    source "$REPO_ROOT/lib/utils.sh"
    source "$REPO_ROOT/lib/paths.sh"
    # Tests drive the helpers off a pinned STATE home without the in-container guard.
    export CCO_ALLOW_HOST_RESOLVE=1
}

# Force host vs in-container context deterministically (the suite itself may run
# inside a container, where /.dockerenv would otherwise pin _cco_in_container true).
_rr_host()      { _cco_in_container() { return 1; }; }
_rr_container() { _cco_in_container() { return 0; }; }

# A docker stub returning a live container id ONLY for the given project labels.
# Usage: _rr_stub_docker_live <label> [<label> ...]
_rr_stub_docker_live() {
    _RR_LIVE=" $* "
    docker() {
        [[ "$1" == ps ]] || { [[ "$1" == info || "$1" == image ]] && return 0; return 0; }
        local args="$*" lbl
        # Extract the queried label from --filter label=cco.project=<lbl>
        lbl=$(printf '%s\n' "$args" | sed -n 's/.*label=cco\.project=\([^ ]*\).*/\1/p')
        [[ -n "$lbl" && "$_RR_LIVE" == *" $lbl "* ]] && printf '%s\n' "id-$lbl"
        return 0
    }
}

# ── mark / unmark ─────────────────────────────────────────────────────

test_rr_mark_creates_and_unmark_removes() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    _cco_running_mark "alpha"
    assert_file_exists "$tmpdir/state/running/alpha" || return 1
    # Body carries informational metadata, not required for reconciliation.
    assert_file_contains "$tmpdir/state/running/alpha" "started_at=" || return 1
    _cco_running_unmark "alpha"
    assert_file_not_exists "$tmpdir/state/running/alpha" || return 1
    # Idempotent: unmark a missing marker is a no-op success.
    _cco_running_unmark "alpha"
}

# ── _cco_session_status: host branch (docker-authoritative) ───────────

test_rr_status_host_docker_authoritative() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    _rr_host
    _rr_stub_docker_live "alpha"
    [[ "$(_cco_session_status alpha)" == running ]] || fail "alpha should be running (docker live)"
    [[ "$(_cco_session_status beta)"  == stopped ]] || fail "beta should be stopped (docker empty)"
    # Host is never 'unknown', even with no registry dir present.
    [[ "$(_cco_session_status beta)" != unknown ]] || fail "host must never report unknown"
}

# ── _cco_session_status: in-container branch (registry read + B4) ─────

test_rr_status_container_reads_registry() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    _rr_container
    # In-container must NOT consult docker — a live stub for beta must be ignored.
    _rr_stub_docker_live "beta"
    mkdir -p "$tmpdir/state/running"
    : > "$tmpdir/state/running/alpha"
    [[ "$(_cco_session_status alpha)" == running ]] || fail "alpha marker → running"
    [[ "$(_cco_session_status beta)"  == stopped ]] || fail "no marker → stopped (docker ignored in-container)"
}

test_rr_status_container_unknown_without_registry() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    # STATE home exists but the running/ dir does not (e.g. cco_access=none → no mount).
    export CCO_STATE_HOME="$tmpdir/state"
    mkdir -p "$tmpdir/state"
    _rr_container
    [[ "$(_cco_session_status alpha)" == unknown ]] || fail "absent registry → unknown (B4), never stopped"
}

# ── reconciliation (host-only backstop reaper) ───────────────────────

test_rr_reconcile_prunes_dead_keeps_live() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    _rr_host
    _cco_running_mark "alpha"   # will be live
    _cco_running_mark "beta"    # will be dead
    _rr_stub_docker_live "alpha"
    _cco_running_reconcile
    assert_file_exists "$tmpdir/state/running/alpha" || return 1
    assert_file_not_exists "$tmpdir/state/running/beta" || return 1
}

# B-DF3: a normal exit does not call `cco stop`, so a marker can be left behind. The
# next host read's reconciliation must reap it (docker ps = truth).
test_rr_no_stop_exit_reaped_on_next_read() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    _rr_host
    _cco_running_mark "ghost"   # session exited without cco stop → stale marker
    _rr_stub_docker_live         # nothing live
    _cco_running_reconcile
    assert_file_not_exists "$tmpdir/state/running/ghost" || return 1
}

test_rr_reconcile_noop_in_container() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    # Seed a marker on the (host-visible) tmp, then reconcile in-container: no full
    # docker in a session → the sweep must be a no-op (never prune).
    mkdir -p "$tmpdir/state/running"; : > "$tmpdir/state/running/alpha"
    _rr_container
    _rr_stub_docker_live          # even if docker were consulted, alpha is dead
    _cco_running_reconcile
    assert_file_exists "$tmpdir/state/running/alpha" || return 1
}

# ── ID-1: the marker is the RECORD of launcher identity ──────────────
#
# Design: environment/design/session-execution-identity.md §ID-1, contract row ID-1.
# The marker body answers a question nothing else could: which cco started this
# session, installed how, from where. Its three fields come from the ONE identity
# producer (`_cco_version`, `_cco_install_provenance`, `REPO_ROOT`).
#
# ⚠ Key PRESENCE does not discriminate, and this was MEASURED, not reasoned about.
# `version=` was written from ${CCO_VERSION:-}, a variable assigned nowhere in the
# repository, so the slot existed and had always held nothing: the field was
# present-and-empty for the whole life of the defect. Restore that line and
# `test_rr_mark_creates_and_unmark_removes` above — the test that looks like it
# covers this file's writer — STILL PASSES, because `assert_file_contains
# "started_at="` asks whether a key is there and never what it holds. Only the VALUE
# assertions below fail. A test that survives the mutation it appears to cover is
# worse than no test: it reports coverage that does not exist.
#
# The producer is driven off a PINNED fixture REPO_ROOT rather than the live tree:
# a version string the suite cannot produce any other way is what proves the field
# is read from $REPO_ROOT/package.json, and `.git` fixes the provenance class.
test_rr_marker_records_launcher_identity() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"

    local fake_root="$tmpdir/cco-clone"
    mkdir -p "$fake_root/.git"
    printf '{"name":"cco","version":"9.9.9-id1"}\n' > "$fake_root/package.json"
    # Dynamic scope: _cco_version / _cco_install_provenance read ${REPO_ROOT} from
    # the caller's frame, so the fixture reaches them without touching the suite's.
    local REPO_ROOT="$fake_root"

    _cco_running_mark "alpha"
    local marker="$tmpdir/state/running/alpha"
    assert_file_exists "$marker" || return 1

    local ver prov root
    ver=$(sed -n 's/^version=//p'    "$marker")
    prov=$(sed -n 's/^provenance=//p' "$marker")
    root=$(sed -n 's/^repo_root=//p'  "$marker")

    # THE assertion the defect fails: non-empty. Stated separately from the equality
    # below so the empty-field failure names itself rather than reading as a mismatch.
    [[ -n "$ver" ]] \
        || fail "ID-1: version= is EMPTY — the marker records no launcher version (the \${CCO_VERSION:-} defect: a slot that never held anything)" || return 1
    assert_equals "9.9.9-id1" "$ver" \
        "ID-1: version= must come from \$REPO_ROOT/package.json via the single producer" || return 1
    assert_equals "clone" "$prov" \
        "ID-1: provenance= must come from _cco_install_provenance (a .git at REPO_ROOT is the 'clone' class)" || return 1
    assert_equals "$fake_root" "$root" \
        "ID-1: repo_root= must record the launching CLI's REPO_ROOT" || return 1
    return 0
}

# The host path stays HERE and nowhere else. This file lives behind the ADR-0047
# privilege boundary (readable in-session only through the elevated `cco __store`),
# which is what makes `repo_root=` safe in the marker and forbidden in the container
# environment (§ID-2, ADR-0059 D6). The pair is asserted from both ends: this row
# says the marker HAS it, test_start_dry_run's ID-2 row says the compose has not.
test_rr_marker_is_the_home_of_the_host_path() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    _rr_source
    export CCO_STATE_HOME="$tmpdir/state"
    local fake_root="$tmpdir/cco-clone"
    mkdir -p "$fake_root/.git"
    printf '{"version":"9.9.9-id1"}\n' > "$fake_root/package.json"
    local REPO_ROOT="$fake_root"

    _cco_running_mark "alpha"
    assert_file_contains "$tmpdir/state/running/alpha" "repo_root=$fake_root" || return 1
    return 0
}
