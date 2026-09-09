#!/usr/bin/env bash
# lib/cmd-build.sh — Build Docker image command
#
# Provides: cmd_build(), _cco_build_ref(), _cco_build_tag_owned()
# Dependencies: colors.sh, utils.sh (_cco_version, _cco_image_identity,
#               _cco_warn_gate), paths.sh (_cco_config_dir,
#               _cco_claude_install_dir, _cco_claude_version_pref,
#               _cco_install_provenance, _cco_dev_active, _cco_dev_find_clone),
#               secrets.sh (_secret_match_content)
# Globals: IMAGE_NAME, REPO_ROOT
# Note: global setup scripts / MCP list live at the personal-store TOP LEVEL
# (~/.cco, design §2.3), written there by `cco init` / `cco init --migrate`,
# alongside the global `.claude/` (flat, ADR-0028 — no `global/` wrapper).

# Build provenance: the source ref this image is built from, as `<branch>@<shortsha>`
# (V1-F3 ≡ V5-8). It is baked to /opt/cco/BUILD so a session can answer "which code is
# this image running?" without trusting the launcher's memory — the e2e §4 template
# has that field precisely BECAUSE v2's cycle-0 was built from the wrong branch and
# the round's results had to be discarded. `.git/` is excluded from the build context,
# so the value is computed here on the host and passed as a build arg.
#
# FAIL-SAFE, never fail-closed: provenance is diagnostic, so anything unknowable —
# no git, no repo (an npm install or a tarball), a detached HEAD — degrades to a
# legible marker rather than breaking the build. A wrong-looking marker is a prompt to
# look; a failed build over a diagnostic field would be a defect of its own.
# Usage: _cco_build_ref [<dir>]   (defaults to $REPO_ROOT)
_cco_build_ref() {
    local dir="${1:-$REPO_ROOT}" branch sha
    command -v git >/dev/null 2>&1 || { printf 'unknown'; return 0; }
    git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
        || { printf 'unknown'; return 0; }
    branch=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null) || branch=""
    sha=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null) || sha=""
    [[ -n "$sha" ]] || { printf 'unknown'; return 0; }
    # Detached HEAD reports the literal "HEAD" as the branch — say so explicitly
    # rather than baking a name that looks like a branch but is not one.
    [[ -z "$branch" || "$branch" == "HEAD" ]] && branch="detached"
    printf '%s@%s' "$branch" "$sha"
}

# ── §PB — the production boundary: who owns the tag being written ────
#
# Design: environment/design/session-execution-identity.md §PB, messages M1/M2/M12.
#
# What was wrong, measured (FI-87): on the ONE verb that rewrites the shared tag,
# `cmd_build` armed no capture and called no gate — there was no pause mechanism at
# all. In the observed incident the prompt appeared only because two unrelated
# config-hygiene warnings happened to be present, and a gate that fires only when
# something else is wrong is not a gate.
#
# ⚠ SCOPED BY THE PROPERTY, NEVER BY A VERB LIST (PB-2). The condition is "this
# invocation writes tag T, and T is not the tag this CLI's environment owns". Only an
# invocation that WRITES a tag can have that property, so no verb list is needed and
# none is written — a list is a lower bound, and when `cco update` grows a call to
# `cco build` the gate must travel with the ACT, not with the verb's name.
#
# The four rows of PB-2's table, in order:
#   dev mode, T is the dev-mapped repository  → owned: friction here is friction on
#                                               the mode that exists to remove it
#   CCO_IMAGE_NAME set explicitly             → owned: the user typed the name, so
#                                               the act is already deliberate
#   npm / brew, T is the production repo      → owned: a distributed CLI producing
#                                               the production image is its purpose
#   clone / unknown, T is the production repo → NOT owned ⇒ M1. FI-87 exactly, and
#                                               CT1, so a CONFIRMATION not a refusal
#
# ⚠ `_cco_install_provenance`'s `-e` probe makes a WORKTREE report `clone` (ADR-0060
# A5) — deliberate, and it is the state rules/git-practices.md mandates the work
# happens in.
#
# Usage: _cco_build_tag_owned <tag>
_cco_build_tag_owned() {
    local tag="${1:-$IMAGE_NAME}"

    # Row 1. The property is the REPOSITORY name, not a recorded variable: dev mode
    # forks the repository and keeps the tag (ADR-0060 D3), so `…-dev` IS the mark.
    # The repository is everything before the LAST `:` after the last `/`, so a
    # registry `host:port` is not mistaken for a tag — the same rule _cco_dev_image
    # applies when it writes the name.
    if _cco_dev_active; then
        local name="${tag##*/}"
        name="${name%%:*}"
        [[ "$name" == *-dev ]] && return 0
    fi

    # Row 2.
    [[ -n "${CCO_IMAGE_NAME:-}" ]] && return 0

    # Rows 3 and 4 both read "…and T is the production repository", and by the time
    # control reaches here that is true BY ELIMINATION: `IMAGE_NAME` has exactly
    # three origins (bin/cco:44) — an explicit CCO_IMAGE_NAME, the dev mapping, or
    # the built-in default — and the first two have already returned. Stating it by
    # elimination rather than by a second copy of the default name is deliberate: a
    # duplicated constant is a thing that can disagree with bin/cco, and it would
    # disagree silently, in the direction that suppresses the warning.
    case "$(_cco_install_provenance)" in
        npm|brew) return 0 ;;
    esac
    return 1
}

cmd_build() {
    local no_cache=""
    local mcp_packages=""
    local cc_version=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-cache) no_cache="--no-cache"; shift ;;
            --mcp-packages) mcp_packages="$2"; shift 2 ;;
            --claude-version) cc_version="$2"; shift 2 ;;
            # ADR-0059 A2 D23, extended to this verb by A3 — the same spelling
            # `cco start` and `cco new` carry, because a user who learned the flag
            # on one gated verb will type it on the other. It ASSUMES YES: the
            # message list is still rendered, only the question at the overwrite
            # gate is skipped. The "nobody is there" spelling stays
            # CCO_NONINTERACTIVE=1, and the two are not interchangeable.
            --yes|-y) CCO_ASSUME_YES=1; shift ;;
            --help|-h)
                cat <<'EOF'
Usage: cco build [--no-cache] [--mcp-packages "pkg1 pkg2"]
                 [--claude-version "x.y.z"] [--yes]

Options:
  --no-cache               Rebuild without Docker cache AND reset the Claude Code
                           install cache (next `cco start` does a fresh install)
  --mcp-packages "pkgs"    Pre-install MCP server npm packages in the image
                           Also reads from ~/.cco/mcp-packages.txt if it exists
  --claude-version "x.y.z" One-off override of the Claude Code channel/version for
                           this build (latest|stable|x.y.z). The persistent
                           preference is the ~/.cco/claude-version config knob
                           (default: latest); Claude Code is installed at first
                           `cco start` and auto-updates in place.
  --yes, -y                Answer the overwrite confirmation: show the messages,
                           do not ask (same as CCO_ASSUME_YES=1;
                           CCO_NONINTERACTIVE=1 instead says there is no terminal
                           at all). A build with nothing to report never asks.
EOF
                return 0
                ;;
            *) die "Unknown option: $1" ;;
        esac
    done

    # ADR-0059 A3 / §PB-1 — arm the capture before the first step that can warn.
    # AFTER argument parsing, so `--help` and a rejected flag leave no buffer behind
    # (the rule `cco start` already follows).
    #
    # 🔴 PB-6 — ARM AND END ARE PAIRED BY THE FRAME THAT ARMED. `_cco_warn_capture_begin`
    # is idempotent, but `_end` DESTROYS the buffer: it flushes, removes the file and
    # unsets the exported path. B1 will call `cco build` from inside `cco update`, and
    # a `cmd_build` that ended the capture unconditionally would take the OUTER verb's
    # buffer with it — everything that verb had deferred printed early, everything it
    # deferred afterwards printed inline. That is ADR-0059 D18's double rendering
    # coming back through the back door. So record whether the buffer was OURS to
    # begin with, using the same predicate `begin` uses for its own idempotence, and
    # end only what we started.
    local _own_capture=1
    [[ -n "${_CCO_WARN_LOG:-}" && -f "${_CCO_WARN_LOG:-}" ]] && _own_capture=0
    _cco_warn_capture_begin

    # Global setup scripts / MCP list live at the personal-store top level
    # (~/.cco, design §2.3) — written there by init/migrate; readers must match.
    local cfg_dir; cfg_dir="$(_cco_config_dir)"

    # Auto-load MCP packages from ~/.cco/mcp-packages.txt
    local mcp_file="$cfg_dir/mcp-packages.txt"
    if [[ -z "$mcp_packages" && -f "$mcp_file" ]]; then
        mcp_packages=$(grep -v '^\s*#' "$mcp_file" | grep -v '^\s*$' | tr '\n' ' ')
        mcp_packages="${mcp_packages% }"  # trim trailing space
    fi

    # On --no-cache, reset the Claude Code native-install cache (ADR-0039,
    # decision 4) so the next `cco start` performs a clean install. The binary is
    # no longer baked into the image — it lives in this CACHE dir, bind-mounted
    # into the container — so a pure image rebuild would otherwise reuse the old
    # install. `cco clean` never touches this dir (CACHE is out of its scope).
    if [[ -n "$no_cache" ]]; then
        local install_dir; install_dir="$(_cco_claude_install_dir)"
        if [[ -d "$install_dir" ]]; then
            # Empty the install CONTENTS but PRESERVE the bin/ and share/ directory
            # NODES: they are Docker Desktop bind-mount sources, and `rm -rf`-ing
            # them triggers a macOS VirtioFS/gRPC-FUSE stale-share bug — the daemon
            # caches a negative entry, so the next `cco start` fails with "mount
            # source path …: no such file or directory" even though cco re-creates
            # the dir host-side before the mount. The entrypoint reinstalls whenever
            # the binary (~/.local/bin/claude) is absent (ADR-0039), so clearing the
            # contents is enough to force a clean install without losing the shared
            # directory nodes.
            find "$install_dir" -mindepth 1 -maxdepth 1 ! -name bin ! -name share \
                -exec rm -rf {} + 2>/dev/null || true
            find "$install_dir/bin" "$install_dir/share" -mindepth 1 -delete 2>/dev/null || true
            mkdir -p "$install_dir/bin" "$install_dir/share"
            info "Reset Claude Code install cache (fresh install on next start)"
        fi
    fi

    check_docker
    # P0 (design: environment/design/session-execution-identity.md §P0, message M0).
    # Announce the SOURCE, not just the target. `cco build` used to name only the image
    # it was about to overwrite, so a build run by an npm-installed cco while the
    # maintainer stood in a clone looked identical to a build of that clone — the
    # incident behind FI-86. The build ref and REPO_ROOT together are what discriminate.
    # `_cco_build_ref` is fail-safe: no git, no repo or a detached HEAD degrade to a
    # legible marker rather than breaking the build.
    #
    # Read ONCE. The announcement and the build-arg below are two consumers of one
    # answer, and `_cco_build_ref` shells out to git: two calls could in principle
    # return different strings (a commit landing between them), so the ref cco
    # ANNOUNCES would not be the ref it BAKES — a divergence invisible from either
    # side, in the one message whose whole job is to say which tree is being built.
    local build_ref; build_ref="$(_cco_build_ref)"
    info "Building '$IMAGE_NAME' from $build_ref ($REPO_ROOT)"

    # ── PB-2: the tag being written is not the one this environment owns (M1) ──
    if ! _cco_build_tag_owned "$IMAGE_NAME"; then
        # What the tag holds NOW is the half of the message that says what is being
        # LOST, and it comes from the shared reader — one `docker image inspect`,
        # never `docker run` (LS-1). An image that is absent or carries no label
        # renders cco's own fail-safe marker rather than an empty gap in a sentence.
        local _cur; _cur=$(_cco_image_identity "$IMAGE_NAME")
        _cur=${_cur%%$'\t'*}
        [[ -n "$_cur" ]] || _cur="unknown"
        warn "this build overwrites '$IMAGE_NAME' — the tag your real sessions use — with code from a $(_cco_install_provenance) cco at $REPO_ROOT ($build_ref). That tag currently holds ${_cur}. To build the developer image instead, run 'cco --dev build'."
    fi

    # ── PB-3: the tree clause (M2) ──────────────────────────────────
    # FI-86's incident shape from the other side: the npm cco rebuilds the published
    # tree while the operator stands in a checkout. There the tag IS owned, so PB-2
    # stays silent and this is the only thing that fires. It reuses the resolver
    # bin/cco already owns for `--dev` target resolution rather than inventing a
    # second walk. PB-2 and PB-3 can fire together; each is one line.
    local _pwd_clone _repo_phys
    _pwd_clone=$(_cco_dev_find_clone "$PWD" 2>/dev/null) || _pwd_clone=""
    if [[ -n "$_pwd_clone" ]]; then
        # Compared PHYSICALLY. `_cco_dev_find_clone` resolves symlinks and REPO_ROOT
        # may not be resolved the same way, and a mismatch on two spellings of ONE
        # tree would warn the maintainer about standing where they are supposed to
        # stand — the fastest way to teach them to ignore the message.
        _repo_phys=$(cd -P "$REPO_ROOT" 2>/dev/null && pwd) || _repo_phys="$REPO_ROOT"
        if [[ "$_pwd_clone" != "$_repo_phys" ]]; then
            warn "you are standing in the cco clone at $_pwd_clone, but this cco builds from $REPO_ROOT. The image will be built from $REPO_ROOT, not from the tree you are in. Run '$_pwd_clone/bin/cco build' to build that tree."
        fi
    fi

    # Bake the Claude Code channel/version default into the image. Precedence:
    # the one-off --claude-version flag, else the ~/.cco/claude-version config
    # knob (default `latest`). `cco start` re-forwards the knob when set; the
    # baked value is the fallback for a knob-less install (ADR-0039 decision 1).
    local build_args=()

    # Build provenance (V1-F3 ≡ V5-8). `.git/` is excluded from the build context
    # (.dockerignore), so the Dockerfile cannot derive this — it must be passed in.
    build_args+=(--build-arg "CCO_BUILD_REF=$build_ref")

    # The second identity field (§ID-4): the CLI version that produced this image.
    # It comes from the SINGLE producer — never a second reader of package.json,
    # which is how `cco --version`, `cco whoami` and the session marker came to
    # answer the same question three different ways. `_cco_version` deliberately
    # prints NOTHING when it cannot answer (no package.json, no jq) and leaves the
    # rendering to its caller; here the rendering is the same fail-safe marker
    # CCO_BUILD_REF uses, so a label that cannot name a version says so in the
    # value rather than by being empty — and the launch classifier reads `unknown`
    # as "no answer", never as agreement with another `unknown`.
    local cco_version; cco_version="$(_cco_version)"
    build_args+=(--build-arg "CCO_VERSION=${cco_version:-unknown}")

    if [[ -n "$cc_version" ]]; then
        build_args+=(--build-arg "CLAUDE_CODE_VERSION=$cc_version")
        info "Pinning Claude Code channel/version (this build): $cc_version"
    else
        local cc_pref; cc_pref="$(_cco_claude_version_pref)"
        build_args+=(--build-arg "CLAUDE_CODE_VERSION=$cc_pref")
        [[ "$cc_pref" != "latest" ]] && info "Claude Code channel/version (config knob): $cc_pref"
    fi
    if [[ -n "$mcp_packages" ]]; then
        build_args+=(--build-arg "MCP_PACKAGES=$mcp_packages")
        info "Pre-installing MCP packages: $mcp_packages"
    fi

    # Include global build-time setup script if present
    local setup_build_file=""
    if [[ -f "$cfg_dir/setup-build.sh" ]]; then
        setup_build_file="$cfg_dir/setup-build.sh"
    elif [[ -f "$cfg_dir/setup.sh" ]]; then
        # Backward compatibility: pre-migration users may still have only setup.sh
        # Check if it contains actual commands (not just comments/blanks)
        if grep -qvE '^\s*$|^\s*#' "$cfg_dir/setup.sh" 2>/dev/null; then
            warn "~/.cco/setup.sh has content but setup-build.sh does not exist."
            warn "Since v2, setup.sh runs at start time (runtime). Build-time commands belong in setup-build.sh."
            warn "Run 'cco update' to migrate, or rename setup.sh → setup-build.sh manually."
            # Use it as build script for backward compat
            setup_build_file="$cfg_dir/setup.sh"
        fi
    fi
    if [[ -n "$setup_build_file" ]]; then
        local setup_content
        setup_content=$(cat "$setup_build_file")
        if [[ -n "$setup_content" ]]; then
            # Warn if script appears to contain secrets (build args are visible in
            # docker history). Use the canonical content matcher (lib/secrets.sh) so
            # this gate never drifts from vault-save / project-export (#10).
            if _secret_match_content "$setup_build_file" >/dev/null 2>&1; then
                warn "$(basename "$setup_build_file") may contain secrets (matched a known secret pattern)."
                warn "Build args are visible in 'docker history'. Move secrets to secrets.env instead."
            fi
            build_args+=(--build-arg "SETUP_BUILD_SCRIPT_CONTENT=$setup_content")
            info "Including $(basename "$setup_build_file") in build"
        fi
    fi

    # ── PB-1/PB-5: the gate, immediately before the tag is written ──
    # The SAME `_cco_warn_gate` (lib/utils.sh) `cco start` and `cco new` use, with
    # its two prompts parameterised — one implementation, per D9's precedent and
    # INV-WG2/WG3. The empty second argument is PB-5's second row: a clean build is
    # not paused, because D20's always-pause is a property of the TUI handover and
    # `cco build` hands the terminal to `docker build`, whose output scrolls back.
    #
    # It must run BEFORE `docker build`, not beside it: after it, the tag has already
    # been overwritten by the time the question is asked, which is the entire point.
    if ! _cco_warn_gate "  Overwrite '$IMAGE_NAME' anyway? [S/a]: " ""; then
        if [[ "$_own_capture" -eq 1 ]]; then _cco_warn_capture_end; fi
        # Exit 0, mirroring `cco start`'s abort: a user decision is not an error.
        info "Aborted — no image built."
        return 0
    fi
    # The buffer has done its job. Ending it here also RENDERS it on the paths where
    # the gate itself did not — no tty, CI, a capture (PB-5a) — so the warning is
    # still read where nobody was there to answer it. Only if it was ours (PB-6).
    if [[ "$_own_capture" -eq 1 ]]; then _cco_warn_capture_end; fi

    docker build $no_cache "${build_args[@]+"${build_args[@]}"}" -t "$IMAGE_NAME" "$REPO_ROOT"
    ok "Image built successfully."
}
