#!/bin/sh
# SessionStart: tell Claude which front end it is in: herdr TUI, Rex or herdr-app (runs on startup,
# resume, clear, compact).
# In herdr-app it also labels this terminal with the Claude session id so it can be resumed later.

input=$(cat)
field() { printf '%s' "$input" | jq -r ".$1 // empty" 2>/dev/null; }

# Claude subagents share the terminal; only the main session reports.
[ -n "$(field agent_id)" ] && exit 0

session_id=$(field session_id)
note="herdr (current; overrides any earlier herdr note in this conversation):"

# Rex is checked first: herdr or herdr-app variables can leak into a Rex pane's environment.
if [ -n "${REX_BLOCK:-}" ]; then
  echo "$note Rex. block=$REX_BLOCK session=${session_id:-?}. Drive tabs, panes and workers with rex (or orch, which uses rex here); never hc or herdr-app, even if they are on PATH: their terminals don't show up in Rex. /orch makes this chat the project orchestrator."
elif [ "${HERDR_ENV:-}" = "1" ] && [ -n "${HERDR_PANE_ID:-}" ]; then
  echo "$note herdr TUI. workspace=${HERDR_WORKSPACE_ID:-?} tab=${HERDR_TAB_ID:-?} pane=$HERDR_PANE_ID session=${session_id:-?}. /orch makes this chat the project orchestrator."
elif [ -n "${HC_TERMINAL_ID:-}" ] && command -v hc >/dev/null 2>&1; then
  [ -n "$session_id" ] && hc label "$HC_TERMINAL_ID" "claude.session=$session_id" >/dev/null 2>&1
  labels=$(hc get "$HC_TERMINAL_ID" --json 2>/dev/null | jq -r '.labels // {} | "space=\(.["herdr.space"] // "?") tab=\(.["herdr.tab"] // "?") orch=\(.orch // "-")"' 2>/dev/null)
  echo "$note herdr-app. terminal=$HC_TERMINAL_ID ${labels:-space=? tab=?} session=${session_id:-?}. /orch makes this chat the project orchestrator."
fi
exit 0
