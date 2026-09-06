#!/usr/bin/env bash
# tests/test_clean.sh — Tests for cco clean command
#
# Decentralized layout (P5): projects are enumerated via the STATE index and
# their artifacts live where cco now writes them — .bak/.new/.tmp under the
# committed <repo>/.cco/ (create_project + host_cco_dir), the generated
# docker-compose.yml in STATE keyed by name (state_project_compose).

test_clean_removes_global_bak() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # Create some .bak files
    echo "backup" > "$HOME/.cco/.claude/settings.json.bak"
    echo "backup" > "$HOME/.cco/.claude/rules/workflow.md.bak"

    run_cco clean
    assert_file_not_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_file_not_exists "$HOME/.cco/.claude/rules/workflow.md.bak"
    assert_output_contains "Removed 2"
}

test_clean_dry_run() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    echo "backup" > "$HOME/.cco/.claude/settings.json.bak"

    run_cco clean --dry-run
    # File should still exist
    assert_file_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_output_contains "Would remove 1"
}

test_clean_no_bak_files() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    run_cco clean
    assert_output_contains "Nothing to clean"
}

test_clean_project_specific() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # A decentralized project with .bak files under its committed <repo>/.cco/.
    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    mkdir -p "$cco/claude/rules"
    echo "backup" > "$cco/claude/settings.json.bak"
    echo "backup" > "$cco/claude/rules/test.md.bak"

    # Also create global .bak (should NOT be cleaned in project scope)
    echo "global-bak" > "$HOME/.cco/.claude/settings.json.bak"

    run_cco clean --project test-proj
    assert_file_not_exists "$cco/claude/settings.json.bak"
    assert_file_not_exists "$cco/claude/rules/test.md.bak"
    # Global .bak should still exist
    assert_file_exists "$HOME/.cco/.claude/settings.json.bak"
}

test_clean_all_bak() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # Create .bak in global
    echo "backup" > "$HOME/.cco/.claude/settings.json.bak"

    # Create project with .bak
    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    echo "backup" > "$cco/claude/test.md.bak"

    run_cco clean --all
    assert_file_not_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_file_not_exists "$cco/claude/test.md.bak"
    assert_output_contains "Removed 2"
}

test_clean_nonexistent_project_warns() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    run_cco clean --project nonexistent && {
        echo "ASSERTION FAILED: expected clean nonexistent project to fail"
        return 1
    }
    return 0
}

test_clean_help() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    run_cco clean --help
    assert_output_contains "Remove files created by"
    assert_output_contains "--dry-run"
    assert_output_contains "--tmp"
    assert_output_contains "--generated"
    assert_output_contains "--all"
}

# ── --tmp category tests ────────────────────────────────────────────

test_clean_tmp_removes_dot_tmp_dirs() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # A project with a dry-run dump under <repo>/.cco/.tmp/
    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    mkdir -p "$cco/.tmp"
    echo "dry-run output" > "$cco/.tmp/docker-compose.yml"

    run_cco clean --tmp
    assert_dir_not_exists "$cco/.tmp"
    assert_output_contains "Removed 1 .tmp/"
}

test_clean_tmp_dry_run() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    mkdir -p "$cco/.tmp"
    echo "content" > "$cco/.tmp/file.txt"

    run_cco clean --tmp --dry-run
    # Dir should still exist
    assert_dir_exists "$cco/.tmp"
    assert_output_contains "Would remove 1 .tmp/"
    assert_output_contains "[dry-run]"
}

test_clean_tmp_project_scoped() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # Two projects with .tmp/ dumps
    create_project "$tmpdir" "proj1" "name: proj1
repos: []"
    create_project "$tmpdir" "proj2" "name: proj2
repos: []"
    local cco1 cco2; cco1=$(host_cco_dir "$tmpdir" "proj1"); cco2=$(host_cco_dir "$tmpdir" "proj2")
    mkdir -p "$cco1/.tmp" "$cco2/.tmp"

    run_cco clean --tmp --project proj1
    assert_dir_not_exists "$cco1/.tmp"
    # proj2 should still have .tmp
    assert_dir_exists "$cco2/.tmp"
}

test_clean_tmp_no_dirs() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    run_cco clean --tmp
    assert_output_contains "Nothing to clean"
}

# ── --generated category tests ──────────────────────────────────────

test_clean_generated_removes_docker_compose() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local compose; compose=$(state_project_compose "test-proj")
    mkdir -p "$(dirname "$compose")"
    echo "generated" > "$compose"

    run_cco clean --generated
    assert_file_not_exists "$compose"
    assert_output_contains "Removed 1 docker-compose.yml"
}

test_clean_generated_dry_run() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local compose; compose=$(state_project_compose "test-proj")
    mkdir -p "$(dirname "$compose")"
    echo "generated" > "$compose"

    run_cco clean --generated --dry-run
    assert_file_exists "$compose"
    assert_output_contains "Would remove 1 docker-compose.yml"
    assert_output_contains "[dry-run]"
}

test_clean_generated_project_scoped() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "proj1" "name: proj1
repos: []"
    create_project "$tmpdir" "proj2" "name: proj2
repos: []"
    local c1 c2; c1=$(state_project_compose "proj1"); c2=$(state_project_compose "proj2")
    mkdir -p "$(dirname "$c1")" "$(dirname "$c2")"
    echo "gen" > "$c1"
    echo "gen" > "$c2"

    run_cco clean --generated --project proj1
    assert_file_not_exists "$c1"
    assert_file_exists "$c2"
}

test_clean_generated_no_files() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    run_cco clean --generated
    assert_output_contains "Nothing to clean"
}

# ── --all category tests ────────────────────────────────────────────

test_clean_all_categories() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    local compose; compose=$(state_project_compose "test-proj")
    mkdir -p "$cco/.tmp" "$(dirname "$compose")"

    # .bak files
    echo "backup" > "$cco/claude/test.md.bak"
    echo "backup" > "$HOME/.cco/.claude/settings.json.bak"
    # .tmp directory
    echo "dry-run" > "$cco/.tmp/compose.yml"
    # docker-compose.yml (generated, in STATE)
    echo "generated" > "$compose"

    run_cco clean --all
    assert_file_not_exists "$cco/claude/test.md.bak"
    assert_file_not_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_dir_not_exists "$cco/.tmp"
    assert_file_not_exists "$compose"

    assert_output_contains "Removed 2 .bak"
    assert_output_contains "Removed 1 .tmp/"
    assert_output_contains "Removed 1 docker-compose.yml"
}

test_clean_all_categories_dry_run() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    local compose; compose=$(state_project_compose "test-proj")
    mkdir -p "$cco/.tmp" "$(dirname "$compose")"

    echo "backup" > "$cco/claude/test.md.bak"
    echo "dry-run" > "$cco/.tmp/compose.yml"
    echo "generated" > "$compose"

    run_cco clean --all --dry-run
    # Everything should still exist
    assert_file_exists "$cco/claude/test.md.bak"
    assert_dir_exists "$cco/.tmp"
    assert_file_exists "$compose"

    assert_output_contains "[dry-run]"
    assert_output_contains "Run without --dry-run"
}

# ── Explicit --bak flag ─────────────────────────────────────────────

test_clean_explicit_bak_flag() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    echo "backup" > "$HOME/.cco/.claude/settings.json.bak"

    run_cco clean --bak
    assert_file_not_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_output_contains "Removed 1 .bak"
}

# ── Default behavior: global + all projects ─────────────────────────

test_clean_default_cleans_global_and_projects() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # Create .bak in global
    echo "backup" > "$HOME/.cco/.claude/settings.json.bak"

    # Create .bak in a project
    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    echo "backup" > "$cco/claude/test.md.bak"

    run_cco clean
    assert_file_not_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_file_not_exists "$cco/claude/test.md.bak"
    assert_output_contains "Removed 2 .bak"
}

# ── Combined Category & Dry-Run Tests ────────────────────────────────

test_clean_all_categories_combined() {
    # All three artifact types (.bak, .tmp/, docker-compose.yml) are removed together
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    local compose; compose=$(state_project_compose "test-proj")
    mkdir -p "$cco/.tmp" "$(dirname "$compose")"

    # .bak files
    echo "backup" > "$cco/claude/test.md.bak"
    # .tmp/ directory
    echo "dry-run artifact" > "$cco/.tmp/compose.yml"
    # docker-compose.yml (generated, in STATE)
    echo "generated" > "$compose"

    run_cco clean --all
    assert_file_not_exists "$cco/claude/test.md.bak"
    assert_dir_not_exists "$cco/.tmp"
    assert_file_not_exists "$compose"
}

test_clean_dry_run_no_deletion() {
    # --dry-run reports but does NOT delete any files
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # Create .bak files
    echo "backup1" > "$HOME/.cco/.claude/settings.json.bak"
    echo "backup2" > "$HOME/.cco/.claude/rules/workflow.md.bak"

    run_cco clean --dry-run
    assert_output_contains "[dry-run]"
    # Files must still exist after dry-run
    assert_file_exists "$HOME/.cco/.claude/settings.json.bak"
    assert_file_exists "$HOME/.cco/.claude/rules/workflow.md.bak"
}

test_clean_nonexistent_project_error() {
    # Cleaning a non-existent project should fail with an error message
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    run_cco clean --project nonexistent && {
        fail "Expected clean --project nonexistent to fail"
        return 1
    }
    return 0
}

# ── Discoverability hint (finding F4) ───────────────────────────────

test_clean_default_hints_non_default_categories() {
    # When the conservative default (.bak) finds nothing but non-default
    # artifacts (.tmp/) exist, 'cco clean' should report "Nothing to clean"
    # AND hint that other categories exist — without touching the .tmp/ dir.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    # A project with a dry-run dump under <repo>/.cco/.tmp/ but NO .bak files
    # (decentralized layout — there is no central CCO_PROJECTS_DIR).
    create_project "$tmpdir" "test-proj" "name: test-proj
repos: []"
    local cco; cco=$(host_cco_dir "$tmpdir" "test-proj")
    mkdir -p "$cco/.tmp"
    echo "dry-run output" > "$cco/.tmp/docker-compose.yml"

    run_cco clean
    assert_output_contains "Nothing to clean"
    # Discoverability tip surfaces the non-default categories
    assert_output_contains "--tmp"
    # The default (.bak-only) clean must NOT remove the .tmp/ artifact
    assert_dir_exists "$cco/.tmp"
}

test_clean_explicit_category_suppresses_hint() {
    # With an explicit category selected, an empty result must NOT print the
    # generic discoverability tip — the user knew exactly what they asked for.
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    run_cco init --lang "English"

    run_cco clean --tmp
    assert_output_contains "Nothing to clean"
    assert_output_not_contains "Tip:"
}

# ── Regression: clean must never touch the Claude install cache (ADR-0039) ──
# The native-install binary lives in CACHE (claude-install/). `cco clean` only
# removes .bak/.tmp/generated artifacts and never scans the CACHE bucket, so a
# `cco clean --all` must leave the install untouched (decision 3).
test_clean_all_preserves_claude_install_cache() {
    local tmpdir; tmpdir=$(mktemp -d); trap "rm -rf '$tmpdir'" EXIT
    setup_cco_env "$tmpdir"
    init_global "$tmpdir" --lang "English"

    local install_dir="$CCO_CACHE_HOME/claude-install"
    mkdir -p "$install_dir/bin" "$install_dir/share"
    printf 'fake-binary\n' > "$install_dir/bin/claude"
    # The request-marker SET (ADR-0039 Amendment A1) — one file per request. The
    # fixture names what the entrypoint actually writes; the retired single-valued
    # .cco-claude-channel would still have passed here, and would have kept a dead
    # filename alive in the suite.
    mkdir -p "$install_dir/bin/.cco-claude-req"
    printf 'request=latest\n' > "$install_dir/bin/.cco-claude-req/latest"

    run_cco clean --all
    assert_file_exists "$install_dir/bin/claude"
    assert_file_exists "$install_dir/bin/.cco-claude-req/latest"
}
