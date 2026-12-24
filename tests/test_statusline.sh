#!/usr/bin/env bash
# tests/test_statusline.sh — the StatusLine hook's rendered line
#
# Contract: context is reported against the model's FULL window, never the
# auto-compact one; plan limits are shown as what is LEFT, and only when present.

# Render the status line for a JSON payload. The credentials path is hardcoded
# in the hook, so the time-dependent auth tag is stripped.
_statusline() {
    printf '%s' "$1" | PROJECT_NAME=demo bash "$REPO_ROOT/config/hooks/statusline.sh" \
        | sed -E 's/ \| (AUTH|auth) .*$//'
}

test_statusline_context_is_relative_to_full_window() {
    # Auto-compact at 500k: Claude Code reports 60%, the full window is at 30%.
    local out
    out=$(_statusline '{"model":{"display_name":"Claude Opus 5.6"},"context_window":{"total_input_tokens":300000,"context_window_size":1000000,"used_percentage":60},"cost":{"total_cost_usd":1.2345}}')
    assert_equals "[demo] Opus 5.6 | ctx 300k/1M (30%) | \$1.23" "$out" || return 1
}

test_statusline_shows_remaining_plan_limits() {
    local out
    out=$(_statusline '{"model":{"display_name":"Opus"},"context_window":{"total_input_tokens":15500,"context_window_size":200000},"rate_limits":{"five_hour":{"used_percentage":23.5},"seven_day":{"used_percentage":41.2}},"cost":{"total_cost_usd":0.05}}')
    assert_equals "[demo] Opus | ctx 15k/200k (7%) | 5h 76% left | 7d 58% left | \$0.05" "$out" || return 1
}

test_statusline_shows_each_limit_independently() {
    local out
    out=$(_statusline '{"model":{"display_name":"Opus"},"context_window":{"total_input_tokens":0,"context_window_size":200000},"rate_limits":{"seven_day":{"used_percentage":100}},"cost":{"total_cost_usd":12}}')
    assert_equals "[demo] Opus | ctx 0/200k (0%) | 7d 0% left | \$12.00" "$out" || return 1
}

test_statusline_survives_missing_or_invalid_input() {
    assert_equals "[demo] unknown | ctx 0 | \$0.00" "$(_statusline '{}')" || return 1
    assert_equals "[demo] unknown" "$(_statusline 'not json')" || return 1
}
