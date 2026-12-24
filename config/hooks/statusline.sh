#!/bin/bash
# StatusLine script: shows project info in Claude Code's status bar.
# Receives JSON on stdin with session data, outputs a single line.
# Must be fast (<100ms) — called frequently, hence the single jq pass.

INPUT=$(cat)
PROJECT="${PROJECT_NAME:-cco}"

# Context is measured against the model's full window (context_window_size).
# Do NOT use context_window.used_percentage: since Claude Code 2.1.336 it is
# relative to the auto-compact window.
# rate_limits is absent without a claude.ai plan and before the first API
# response, and each window can be missing on its own: show only what exists.
BODY=$(printf '%s' "$INPUT" | jq -r '
    def tokens:
        if . >= 1000000 then "\((. / 100000 | floor) / 10)M"
        elif . >= 1000 then "\(. / 1000 | floor)k"
        else "\(.)" end;
    def cents:
        (. * 100 | round) as $c
        | "\($c / 100 | floor).\($c % 100 | if . < 10 then "0\(.)" else "\(.)" end)";
    def left($window):
        if .used_percentage == null then empty
        else "\($window) \([100 - .used_percentage, 0] | max | floor)% left" end;

    (.context_window.total_input_tokens // 0) as $used
    | (.context_window.context_window_size // 0) as $size
    | [
        (.model.display_name // "unknown" | sub("Claude "; "")),
        (if $size > 0
         then "ctx \($used | tokens)/\($size | tokens) (\($used * 100 / $size | floor)%)"
         else "ctx \($used | tokens)" end),
        (.rate_limits.five_hour | left("5h")),
        (.rate_limits.seven_day | left("7d")),
        "$\(.cost.total_cost_usd // 0 | cents)"
      ]
    | join(" | ")
' 2>/dev/null)
BODY="${BODY:-unknown}"

AUTH_TAG=""
CREDS="/home/claude/.claude/.credentials.json"
if [ -f "$CREDS" ]; then
    EXPIRES=$(jq -r '.claudeAiOauth.expiresAt // 0' "$CREDS" 2>/dev/null || echo 0)
    NOW_MS=$(($(date +%s) * 1000))
    REMAINING_MIN=$(( (EXPIRES - NOW_MS) / 60000 ))
    if [ "$REMAINING_MIN" -le 0 ]; then
        AUTH_TAG=" | AUTH EXPIRED"
    elif [ "$REMAINING_MIN" -le 10 ]; then
        AUTH_TAG=" | AUTH ${REMAINING_MIN}m!"
    elif [ "$REMAINING_MIN" -le 30 ]; then
        AUTH_TAG=" | auth ${REMAINING_MIN}m"
    fi
fi

printf "[%s] %s%s" "$PROJECT" "$BODY" "$AUTH_TAG"
