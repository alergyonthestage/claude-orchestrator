#!/usr/bin/env bash
# tests/test_utils.sh — general utility helpers (lib/utils.sh)
#
# Focus: _peel_tab(), the centralized TAB-record splitter that replaces the
# "peel by hand" idiom in the coordinate readers. The behaviour that justifies
# a dedicated helper (and forbids `IFS=$'\t' read`) is empty-MIDDLE-field
# survival — tab is whitespace to `read`, which would collapse them.

_utils_test_env() {
    source "$REPO_ROOT/lib/colors.sh"
    source "$REPO_ROOT/lib/utils.sh"
}

test_peel_tab_three_fields() {
    _utils_test_env
    local name url ref
    _peel_tab "$(printf 'myrepo\thttps://x/r.git\tmain')" name url ref
    [[ "$name" == "myrepo" ]]          || fail "name, got: $name"
    [[ "$url" == "https://x/r.git" ]]  || fail "url, got: $url"
    [[ "$ref" == "main" ]]             || fail "ref, got: $ref"
}

# The whole point: an empty MIDDLE field must survive (a url-less repo coord
# emitted as "name\t\tref"). `IFS=$'\t' read` would collapse it to name=, ref=.
test_peel_tab_empty_middle_survives() {
    _utils_test_env
    local name url ref
    _peel_tab "$(printf 'myrepo\t\tmain')" name url ref
    [[ "$name" == "myrepo" ]] || fail "name, got: $name"
    [[ -z "$url" ]]           || fail "url should be empty, got: $url"
    [[ "$ref" == "main" ]]    || fail "ref, got: $ref"
}

# An authored pack coordinate ("name" with empty url/ref/resource) is emitted
# as "name\t\t\t" (three trailing tabs) — all coordinate fields empty.
test_peel_tab_all_trailing_empty() {
    _utils_test_env
    local name url ref resource
    _peel_tab "$(printf 'mypack\t\t\t')" name url ref resource
    [[ "$name" == "mypack" ]] || fail "name, got: $name"
    [[ -z "$url" ]]           || fail "url empty, got: $url"
    [[ -z "$ref" ]]           || fail "ref empty, got: $ref"
    [[ -z "$resource" ]]      || fail "resource empty, got: $resource"
}

# Naming fewer vars than fields: trailing fields are ignored (the repos/coords
# call peels only name+url out of a name\turl\tref record).
test_peel_tab_fewer_vars_ignores_trailing() {
    _utils_test_env
    local name url
    _peel_tab "$(printf 'myrepo\thttps://x\tmain')" name url
    [[ "$name" == "myrepo" ]]    || fail "name, got: $name"
    [[ "$url" == "https://x" ]]  || fail "url must be exactly field 2 (no remainder), got: $url"
}

# Naming more vars than fields: the missing fields yield empty vars.
test_peel_tab_more_vars_than_fields() {
    _utils_test_env
    local name url ref
    _peel_tab "$(printf 'onlyname\t')" name url ref
    [[ "$name" == "onlyname" ]] || fail "name, got: $name"
    [[ -z "$url" ]]             || fail "url empty, got: $url"
    [[ -z "$ref" ]]             || fail "ref empty, got: $ref"
}

# llms coordinate shape: name\tdesc\tvariant\turl — naming all four positions
# extracts url correctly even though desc/variant sit between.
test_peel_tab_llms_four_fields() {
    _utils_test_env
    local name desc variant url
    _peel_tab "$(printf 'pydoc\tPython docs\tfull\thttps://llms.txt')" name desc variant url
    [[ "$name" == "pydoc" ]]            || fail "name, got: $name"
    [[ "$desc" == "Python docs" ]]      || fail "desc, got: $desc"
    [[ "$variant" == "full" ]]          || fail "variant, got: $variant"
    [[ "$url" == "https://llms.txt" ]]  || fail "url, got: $url"
}

# Spaces inside a field are part of the value (only TAB delimits).
test_peel_tab_preserves_spaces_in_field() {
    _utils_test_env
    local name desc
    _peel_tab "$(printf 'n\ta b  c')" name desc
    [[ "$desc" == "a b  c" ]] || fail "spaces must be preserved, got: $desc"
}

# _compose_vol — bind-mount volume lines must be YAML-double-quoted so a host
# path with a space (e.g. `Cave gif`) or a leading reserved char (`@`) cannot
# break `docker compose` parsing ('found character that cannot start any token').
test_compose_vol_quotes_space_path() {
    _utils_test_env
    local out; out=$(_compose_vol "/home/Cave gif" "/workspace/ref" "ro")
    assert_equals '      - "/home/Cave gif:/workspace/ref:ro"' "$out" \
        "a space-bearing host path must be double-quoted, with the mode suffix"
}

test_compose_vol_no_mode_omits_suffix() {
    _utils_test_env
    local out; out=$(_compose_vol "/a b" "/c")
    assert_equals '      - "/a b:/c"' "$out" "no mode → quoted host:container, no trailing :mode"
}

test_compose_vol_quotes_reserved_leading_char() {
    _utils_test_env
    # An '@'-leading source (reserved YAML indicator) must be quoted so it stays
    # a plain scalar instead of an alias/tag token that aborts the parser.
    local out; out=$(_compose_vol "@local" "/workspace/x" "ro")
    assert_equals '      - "@local:/workspace/x:ro"' "$out" "a reserved leading char must be quoted"
}

# ── _strip_surrounding_quotes (ADR-0050 D8 — path-input quote hygiene) ──

test_strip_quotes_single_and_double() {
    _utils_test_env
    [[ "$(_strip_surrounding_quotes "'/my/repo'")" == "/my/repo" ]] || fail "single-quote strip"
    [[ "$(_strip_surrounding_quotes '"/my/repo"')" == "/my/repo" ]] || fail "double-quote strip"
}

test_strip_quotes_noop_on_unquoted_and_unbalanced() {
    _utils_test_env
    [[ "$(_strip_surrounding_quotes "/my/repo")"  == "/my/repo" ]]  || fail "unquoted must be untouched"
    [[ "$(_strip_surrounding_quotes "'/my/repo")" == "'/my/repo" ]] || fail "unbalanced leading quote must be literal"
    [[ "$(_strip_surrounding_quotes '"')"          == '"' ]]         || fail "a lone quote must be literal"
}

test_strip_quotes_preserves_inner_characters() {
    _utils_test_env
    # only the OUTER pair is stripped; an inner quote survives.
    [[ "$(_strip_surrounding_quotes '"/a/O'\''Brien"')" == "/a/O'Brien" ]] || fail "inner quote must survive"
}

# ── _cco_image_identity's record: the same empty-MIDDLE-field hazard ──
#
# The identity reader (§ID-4 / §LS-1) emits "<build-ref>\t<version>\t<read-state>",
# and an image that carries a build ref but NO version label — every image built
# before `cco.version` landed — produces exactly the shape this file exists for:
# "develop@abc1234\t\tok", an empty MIDDLE field. Parsed with `IFS=$'\t' read` the
# third field lands in the second variable and the read-state comes back EMPTY,
# which the divergence classifier would then read as "the image was readable".
#
# The mock is deliberately dumber than real docker: it ignores the `--format`
# template and prints the record shape under test, so what is measured is the
# READER's handling of that shape and not the mock's fidelity.
_utils_mock_docker() {
    local dir="$1" body="$2"
    mkdir -p "$dir"
    printf '#!/usr/bin/env bash\n%s\n' "$body" > "$dir/docker"
    chmod +x "$dir/docker"
}

test_image_identity_record_survives_a_missing_version_label() {
    _utils_test_env
    local tmp; tmp=$(mktemp -d); trap "rm -rf '$tmp'" EXIT
    _utils_mock_docker "$tmp/bin" "printf '%s\\t\\n' 'develop@abc1234'"
    local PATH="$tmp/bin:$PATH"

    local rec ref ver state
    rec=$(_cco_image_identity "probe:latest")
    _peel_tab "$rec" ref ver state
    [[ "$ref" == "develop@abc1234" ]] || fail "build ref, got: '$ref'" || return 1
    [[ -z "$ver" ]]                   || fail "the absent version label must stay EMPTY, got: '$ver'" || return 1
    [[ "$state" == "ok" ]]            || fail "the read SUCCEEDED, so the state must be 'ok', got: '$state'" || return 1

    # Discrimination: the banned idiom really does get this record wrong, so the
    # assertions above measure the hazard rather than restating a tautology.
    local r_ref r_ver r_state
    IFS=$'\t' read -r r_ref r_ver r_state <<< "$rec"
    [[ "$r_state" != "ok" ]] \
        || fail "the empty-middle hazard is not reproducible on this record, so this test measures nothing" || return 1
    return 0
}

test_image_identity_reports_an_unreadable_image_as_such() {
    # An image that is not on this machine — reachable precisely because the launch
    # check keys on the RESOLVED `docker.image`, which a project may pin to
    # something never built here. Both labels come back empty, exactly as they do
    # for an image that simply carries none, so the record must say WHICH: the two
    # are the same outcome (`unknown`) with different reasons, and a reason that
    # misdescribes what was observed sends the reader looking in the wrong place.
    _utils_test_env
    local tmp; tmp=$(mktemp -d); trap "rm -rf '$tmp'" EXIT
    _utils_mock_docker "$tmp/bin" "exit 1"
    local PATH="$tmp/bin:$PATH"

    local rec ref ver state
    rec=$(_cco_image_identity "probe:absent")
    _peel_tab "$rec" ref ver state
    [[ -z "$ref" && -z "$ver" ]] \
        || fail "a failed read must yield no labels, got ref='$ref' ver='$ver'" || return 1
    [[ "$state" == "unreadable" ]] \
        || fail "a non-zero 'docker image inspect' must be reported as unreadable, got: '$state'" || return 1

    # …and the reader still returns 0. Every caller reads it through `x=$(…)`,
    # where under `set -e` a non-zero substitution would abort the whole verb —
    # turning an image cco merely cannot identify into a launch that fails.
    local rc=0
    _cco_image_identity "probe:absent" >/dev/null || rc=$?
    [[ "$rc" -eq 0 ]] \
        || fail "_cco_image_identity must always return 0; 'nothing' is an answer, not an error (rc=$rc)" || return 1
    return 0
}

# The consequence of getting that record wrong, measured where it BITES.
#
# An image with a build ref but no `cco.version` is every image built before that
# label landed. Parsed with the banned idiom the read-state ("ok") lands in the
# VERSION variable, so the end-user tier compares the string `ok` against this
# CLI's version, finds them different, and REFUSES THE LAUNCH — a `die` over a
# comparison nobody made. That is the mirror of the `unknown == unknown` false
# success this whole policy is built against, and the more expensive half: a false
# success costs a stale session, a false failure costs every session.
#
# Asserted on the classifier rather than on `cco start` because the outcome is a
# refusal: this pins the classification itself, so the refusal cannot be reached.
test_divergence_class_is_unknown_when_the_version_label_is_absent() {
    _utils_test_env
    source "$REPO_ROOT/lib/paths.sh"
    source "$REPO_ROOT/lib/cmd-build.sh"

    local tmp; tmp=$(mktemp -d); trap "rm -rf '$tmp'" EXIT
    _utils_mock_docker "$tmp/bin" "printf '%s\\t\\n' 'develop@abc1234'"
    local PATH="$tmp/bin:$PATH"

    # An END-USER install: under node_modules/@claude-orchestrator/cco (⇒ npm) with
    # no `.git`, so the version label is the oracle and the build ref is not.
    local root="$tmp/node_modules/@claude-orchestrator/cco"
    mkdir -p "$root"
    printf '{ "name": "@claude-orchestrator/cco", "version": "0.7.0" }\n' > "$root/package.json"
    local REPO_ROOT="$root"
    [[ "$(_cco_install_provenance)" == "npm" ]] \
        || fail "fixture broken: provenance is '$(_cco_install_provenance)', not npm — the end-user tier is not being exercised" || return 1

    local rec class tier reason
    rec=$(_cco_divergence_class "probe:latest")
    _peel_tab "$rec" class tier reason
    [[ "$tier" == "enduser" ]] \
        || fail "fixture broken: tier is '$tier', not enduser" || return 1
    [[ "$class" == "unknown" ]] \
        || fail "an absent cco.version label is UNKNOWN, never a divergence — got class='$class' reason='$reason' (record: $(printf '%s' "$rec" | cat -v))" || return 1
    case "$reason" in
        *"cco.version"*) : ;;
        *) fail "the reason must name the label that was missing, got: '$reason'"; return 1 ;;
    esac
    return 0
}
