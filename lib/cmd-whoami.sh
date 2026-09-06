#!/usr/bin/env bash
# lib/cmd-whoami.sh — `cco whoami`: minimal session-state introspection (F4).
#
# Reports the session's own resolved access state so an in-container agent can
# reason about what it may read/write WITHOUT trial-and-error against the shim.
# It consumes the F4 exports (CCO_CCO_ACCESS / CCO_CLAUDE_ACCESS /
# CCO_SHOW_HOST_PATHS / PROJECT_NAME / CCO_CONFIG_TARGETS) and the ADR-0043 scope
# maps (access-scope.sh) — no filesystem probing. Read-safe, always available at
# any read level; refused only at `none` (where cco is refused wholesale, R6).
#
# NOTE: the verb NAME is provisional. The post-fix CLI-UX review finalizes it
# (`whoami` vs `session`; whether to reserve `cco status` for global cco state).
# This ships the CAPABILITY under a working name (fix design 02 §F4, ratified).
#
# Provides: cmd_whoami()
# Dependencies: colors.sh, paths.sh (_cco_container_operator,
#   _cco_install_provenance), access-scope.sh, yaml.sh (yml_get_repo_coords,
#   for the mounted-repos line)

# Mounted code repos for the R1 identity block: the repo names in the session's
# /workspace/project.yml that are actually present as directories under /workspace
# (the mount happened). Reads only the mounted manifest + a dir test — no index or
# store probe (those sit behind the ADR-0047 boundary). Empty when config-only
# (e.g. config-editor global mode, or a repo-free built-in). Comma-joined.
_whoami_mounted_repos() {
    local pyml="/workspace/project.yml" name out=""
    [[ -f "$pyml" ]] || return 0
    while IFS=$'\t' read -r name _; do
        [[ -z "$name" ]] && continue
        [[ -d "/workspace/$name" ]] || continue
        out+="${out:+, }$name"
    done < <(yml_get_repo_coords "$pyml" 2>/dev/null)
    printf '%s' "$out"
}

cmd_whoami() {
    case "${1:-}" in
        -h|--help)
            cat <<'EOF'
Usage: cco whoami

Report this session's resolved access state: the cco/claude access levels, the
current project (and config-editor targets, if any), and which config trees are
writable vs read-only. Read-only, always available in a session.

On the host (no session envelope) it reports instead which cco binary is running
and where it came from: version, install provenance, and the resolved REPO_ROOT.
EOF
            return 0
            ;;
    esac

    # On the host there is no session envelope — cco runs unrestricted.
    if ! _cco_container_operator; then
        info "Not in a cco session (host context) — cco runs unrestricted here."
        # Which cco is this, and where does it run from (FI-80)? Neither existing
        # oracle discriminates: `cco --version` answers the same string from an npm
        # install and from a clone, and `which cco` answers PATH order rather than
        # the REPO_ROOT the readlink loop (bin/cco) actually resolved through the
        # symlink. Version + provenance + REPO_ROOT together do. Emitted BEFORE the
        # sandbox block because identity comes first and the sandbox is a modifier
        # on it — mirroring the in-container branch, which opens with Session.
        #
        # Same source of truth as `cco --version` and the running-registry marker,
        # because all three now call the ONE producer, _cco_version() in lib/utils.sh
        # (§ID-1). When it cannot be read (no jq, no package.json) it prints nothing
        # and this surface renders the literal `unknown` — an empty or invented
        # version would be read as an answer.
        local _ver; _ver=$(_cco_version)
        echo ""
        printf '%bcco CLI%b\n' "$BOLD" "$NC"
        printf '  version:      %s\n' "${_ver:-unknown}"
        printf '  provenance:   %s\n' "$(_cco_install_provenance)"
        printf '  REPO_ROOT:    %s\n' "${REPO_ROOT:-unknown}"
        # Developer sandbox indicator (ADR-0052 §7): when engaged, the internal
        # buckets are isolated so a dev binary never collides with the published
        # one. Surfaced HERE (host branch) because the sandbox is a host-developer
        # tool — a real session never runs it. Report the resolved bucket paths so a
        # sandbox session is never mistaken for the real one.
        if _cco_dev_sandbox_active; then
            echo ""
            printf '%bDeveloper sandbox%b  internal state isolated (ADR-0052 §7)\n' "$BOLD" "$NC"
            printf '  sandbox root:  %s\n' "${CCO_DEV_SANDBOX_ROOT:-$(_cco_dev_sandbox_root)}"
            printf '  STATE:         %s\n' "$(_cco_state_dir)"
            printf '  DATA:          %s\n' "$(_cco_data_dir)"
            printf '  CACHE:         %s\n' "$(_cco_cache_dir)"
            printf '  CONFIG:        %s  (shared — not sandboxed)\n' "$(_cco_config_dir)"
        fi
        return 0
    fi

    # The resolved (G,Pc,Po) triple is the single source; read/write scopes are the
    # ordinal display over it, and each config tree's rw/ro/— is its axis value
    # (ADR-0046 §7). whoami+ (A1 §4.5): render the triple explicitly and state that
    # enforcement is the ADR-0047 privilege boundary.
    local rscope wscope _wg _wpc _wpo
    rscope=$(_env_read_scope)
    wscope=$(_env_write_scope)
    read -r _wg _wpc _wpo <<< "$(_env_triple)"

    # rw/ro/— for an axis value (rw>ro>none).
    # `ask` MUST be spelled out: the fallback renders an unknown value as '—',
    # which reads as "no access" — the opposite of what ask grants (ADR-0057 D1).
    _wm() { case "$1" in rw) printf 'rw' ;; ask) printf 'ask' ;; ro) printf 'ro' ;; *) printf '—' ;; esac; }

    # ── Session identity (R1) ────────────────────────────────────────────
    # Identity first (the envelope), THEN access. In a config-editor session the
    # PROJECT_NAME is the synthetic 'config-editor' (the envelope) while the projects
    # it EDITS are CCO_CONFIG_TARGETS — two distinct concepts the old single 'project'
    # line conflated. Whether code repos are mounted (repo-aware authoring / a normal
    # session) vs config-only is surfaced too (answers "solo la .cco o anche il repo?").
    printf '%bSession%b\n' "$BOLD" "$NC"
    printf '  identity:         %s\n' "${PROJECT_NAME:-(none)}"
    [[ -n "${CCO_CONFIG_TARGETS:-}" ]] && \
        printf '  editing target:   %s\n' "${CCO_CONFIG_TARGETS//,/, }"
    local _repos; _repos=$(_whoami_mounted_repos)
    printf '  code repos:       %s\n' "${_repos:-— (config only)}"
    # Build provenance (V1-F3): which source ref this IMAGE was built from, baked at
    # /opt/cco/BUILD by the Dockerfile. Reported next to the access lines because the
    # e2e §4 template asks for both together, and because "the fix is in" is a claim
    # about the image, not the working tree — the two diverge constantly in self-dev
    # (a lib/ edit is invisible to a store-touching verb until the next `cco build`).
    # Absent on an image built before this landed: say so, never fabricate.
    local _build="unknown"
    [[ -r /opt/cco/BUILD ]] && read -r _build < /opt/cco/BUILD
    printf '  image built from: %s\n' "${_build:-unknown}"
    # ID-2 (design: environment/design/session-execution-identity.md §ID-2): which cco
    # LAUNCHED this session, and how that cco was installed. Distinct from the line
    # above it: `image built from` is the cco baked into the container, `launched by`
    # is the CLI on the host that started it. They are separate artefacts and they
    # diverge constantly — that divergence is the whole subject of the design.
    #
    # 🔴 DIAGNOSTIC ONLY (ID-3). The container environment is agent-mutable, so nothing
    # may gate on this; every enforcement decision runs host-side before the container
    # exists. Reported here, never enforced here.
    #
    # Absent on a session started by a cco that predates the record: say `unknown`,
    # never fabricate — the same rule the line above follows. REPO_ROOT is deliberately
    # not among these values (ADR-0059 D6); it lives in the host-side marker.
    local _lv="${CCO_LAUNCHER_VERSION:-}" _lp="${CCO_LAUNCHER_PROVENANCE:-}"
    local _launched="unknown"
    [[ -n "$_lv" ]] && _launched="cco $_lv"
    [[ -n "$_lp" ]] && _launched="$_launched ($_lp)"
    printf '  launched by:      %s\n' "$_launched"
    echo ""

    # ── Access (R2) ──────────────────────────────────────────────────────
    # One canonical form per line, no byte-duplication: `level` names the PRESET when
    # the resolved triple is symmetric, else `custom (…)` carrying the granular form
    # (the copy-pasteable --cco-access identity); `triple` is the explicit, readable
    # G/Pc/Po + read/write scope. Presets pass back by name, custom by its granular.
    local level_display preset
    if preset=$(_cco_triple_preset "$_wg $_wpc $_wpo"); then
        level_display="$preset"
    else
        level_display="custom (global=${_wg},current=${_wpc},others=${_wpo})"
    fi
    # claude_access is the Axis-B triple (Cr,Cp,Cg,Co) — the .claude AUTHORING trees
    # (ADR-0049); CCO_CLAUDE_ACCESS is its label, CCO_CLAUDE_TRIPLE the axes.
    local _cr _cp _cg _co
    IFS=, read -r _cr _cp _cg _co <<< "${CCO_CLAUDE_TRIPLE:-ro,ro,ro,ro}"
    # ADR-0057 D2: Axis B carries a SECOND dimension — the resource classes. The
    # tree axes alone no longer describe the session: a default one is all-ro on
    # every tree and can still write a CLAUDE.md behind a prompt. Both dimensions
    # are reported, and the per-tree lines below show the RESOLVED cells rather
    # than the tree axis, because the cell is what actually governs the file.
    local _emd _eru _eag _esk _matrix
    IFS=, read -r _emd _eru _eag _esk <<< "${CCO_CLAUDE_ENTRIES:-ask,ro,ro,ro}"
    _matrix=$(_claude_matrix "$_cr" "$_cp" "$_cg" "$_co" "$_emd" "$_eru" "$_eag" "$_esk")
    printf '%bAccess%b\n' "$BOLD" "$NC"
    printf '  level:            %s\n' "$level_display"
    printf '  triple:           G=%s Pc=%s Po=%s  (read: %s, write: %s)\n' \
        "$_wg" "$_wpc" "$_wpo" "$rscope" "$wscope"
    printf '  claude_access:    %s\n' "${CCO_CLAUDE_ACCESS:-none}"
    printf '  claude triple:    Cr=%s Cp=%s Cg=%s Co=%s\n' "$_cr" "$_cp" "$_cg" "$_co"
    printf '  claude entries:   claude_md=%s rules=%s agents=%s skills=%s\n' "$_emd" "$_eru" "$_eag" "$_esk"
    printf '  show_host_paths:  %s\n' "${CCO_SHOW_HOST_PATHS:-true}"
    echo ""
    printf '%bConfig trees (.cco)%b\n' "$BOLD" "$NC"
    printf '  project config (<repo>/.cco):        %s\n' "$(_wm "$_wpc")"
    printf '  personal store (~/.cco) + registry:  %s\n' "$(_wm "$_wg")"
    printf '  llms cache:                          %s\n' "$(_wm "$_wg")"
    if [[ "$(_cco_axis_rank "$_wpo")" -ge 1 ]]; then
        printf "  other projects' config:              %s\n" "$(_wm "$_wpo")"
    fi
    echo ""
    printf '%bAuthoring trees (.claude)%b\n' "$BOLD" "$NC"
    printf '  repo-native <repo>/.claude (Cr):     %s\n' "$(_wm "$_cr")"
    printf '  project <repo>/.cco/claude (Cp):     %s\n' "$(_wm "$_cp")"
    printf '  global ~/.cco/.claude (Cg):          %s\n' "$(_wm "$_cg")"
    if [[ "$(_cco_axis_rank "$_co")" -ge 1 ]] && [[ "$_co" == "rw" ]]; then
        printf "  other projects' .claude (Co):        %s\n" "$(_wm "$_co")"
    fi
    echo ""
    # The resolved matrix, only where it says something the tree lines do not: a
    # cell that differs from its tree's own mode. That is exactly the set of files
    # whose governance would surprise someone reading the trees alone — chiefly
    # CLAUDE.md, which is `ask` by default on two trees that are otherwise ro.
    local _mrow_shown=0 _mtree _mcls _mcell _mtreemode _mlabel
    for _mtree in repo current global others; do
        for _mcls in $(_claude_classes); do
            _mcell=$(_claude_matrix_get "$_matrix" "$_mtree" "$_mcls")
            _mtreemode=$(_claude_matrix_get "$_matrix" "$_mtree" '*')
            [[ "$_mcell" == "$_mtreemode" ]] && continue
            if [[ "$_mrow_shown" -eq 0 ]]; then
                printf '%bResolved cells that differ from their tree%b\n' "$BOLD" "$NC"
                _mrow_shown=1
            fi
            _mlabel=$(_claude_class_entry "$_mcls")
            printf '  %-8s %-12s %s\n' "$_mtree" "$_mlabel" "$(_wm "$_mcell")"
        done
    done
    if [[ "$_mrow_shown" -eq 1 ]]; then
        # `ask` is not a grant of write; it is the capability to REQUEST one. Every
        # write behind it ends in a human decision, so it does not weaken minimum
        # privilege — it makes the decision timely instead of anticipated.
        printf '  (ask = the mount is writable, every write prompts — ADR-0057)\n'
        echo ""
    fi
    # ── Agent teams: the coordination guarantee (ADR-0058 D6/D9) ─────────
    # Teams are enabled at the managed layer, so a teammate's deliverable travels
    # only through SendMessage. cco therefore GRANTS the coordination set to every
    # restricted agent it mounts — a real capability (cross-session messaging), so
    # it is declared here rather than left as a side effect (D9).
    #
    # ⚠ The uncovered list is the load-bearing half. Three cases keep the pre-fix
    # behaviour by design (a writable tree — D10, an unparsable definition — D11,
    # an explicit disallowedTools denial — A3), and a teammate using one of those
    # finishes its work and loses it. Until A5 lands this is the only place the
    # user can READ that, so it is never abbreviated away.
    echo ""
    printf '%bAgent teams%b\n' "$BOLD" "$NC"
    printf '  guaranteed to restricted agents: %s\n' "$(_cco_coordination_tools_csv | sed 's/,/, /g')"
    if [[ -r /etc/cco/agents-report ]]; then
        local _aline _ak _at _as _ad _anorm="" _abad="" _an=0 _ab=0
        while IFS= read -r _aline; do
            [[ -z "$_aline" ]] && continue
            _peel_tab "$_aline" _ak _at _as _ad
            case "$_ak" in
                normalized) _an=$((_an + 1)); _anorm="${_anorm:+$_anorm, }$(basename "$_as")" ;;
                rw-skipped) _ab=$((_ab + 1)); _abad="${_abad:+$_abad; }$(basename "$_as") [tree writable]" ;;
                excluded)   _ab=$((_ab + 1)); _abad="${_abad:+$_abad; }$(basename "$_as") [disallowedTools]" ;;
                unparsable) _ab=$((_ab + 1)); _abad="${_abad:+$_abad; }$(basename "$_as") [$_ad]" ;;
            esac
        done < /etc/cco/agents-report
        printf '  widened for this session (%s):    %s\n' "$_an" "${_anorm:-—}"
        printf '  NO return channel (%s):           %s\n' "$_ab" "${_abad:-—}"
    else
        printf '  per-agent status:                — (session predates ADR-0058)\n'
    fi
    echo ""

    # Enforcement note (ADR-0047): the internal store (STATE index, DATA
    # registries, CACHE internals) is confined behind a mode-0700 cco-svc root the
    # agent cannot traverse; store-touching verbs are re-executed through a setuid
    # helper that re-checks this triple against the trusted session descriptor. So
    # these access values are enforced by a privilege boundary, not merely by
    # output-filtering — a raw read of the internal store fails with EACCES.
    printf '%bEnforcement%b  internal store confined behind the ADR-0047 privilege boundary —\n' "$BOLD" "$NC"
    printf '              store reads/writes are gated by this triple via the setuid cco-svc\n'
    printf '              helper (a raw read of the store fails), not just output-filtered.\n'
    return 0
}
