#!/bin/bash
# Claude Code's default status line: /usr/local/bin/claude-statusline.sh, set in
# claude-managed-settings.json. Two jobs:
#
# 1. Keep the latest plan usage in /data/workspace/.agents/claude-usage/, one
#    file per account, where dispatch's agent server reads it. Only where
#    /data/workspace/.agents exists.
# 2. Print the line. Managed settings beat the user's own, so a statusLine in
#    ~/.claude/settings.json would never run: this hands over to it when there
#    is one, and prints a short default line otherwise.
#
# Only the user's settings.json counts, not a project's .claude/settings.json.
# Of the user's statusLine only `command` can be honoured: Claude takes padding,
# refreshInterval and hideVimModeIndicator from the managed settings.

input=$(cat)
config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
agents="${CLAUDE_STATUSLINE_AGENTS_DIR:-/data/workspace/.agents}" # set by the tests

# Written to a temporary file first, so that a reader never sees half of it.
# Claude may kill this script at any point, hence the trap.
if [ -d "$agents" ]; then
  usage=$(jq -c 'select(.rate_limits | type == "object") | .rate_limits + {at: (now | floor)}' <<<"$input" 2>/dev/null)
  if [ -n "$usage" ]; then
    account=$(basename "$config"); account=${account#.claude-}; account=${account#.}
    dir=$agents/claude-usage
    tmp=$dir/.$account.$$
    trap 'rm -f "$tmp"' EXIT
    trap 'exit 143' TERM INT HUP
    { mkdir -p "$dir" && printf '%s\n' "$usage" > "$tmp" && mv -f "$tmp" "$dir/$account.json"; } 2>/dev/null
    rm -f "$tmp"
    trap - EXIT TERM INT HUP
  fi
fi

# The variable stops a loop when the user's own command is this script.
if [ -z "${CLAUDE_STATUSLINE_HANDOVER:-}" ]; then
  own=$(jq -r '.statusLine.command // empty' "$config/settings.json" 2>/dev/null)
  if [ -n "$own" ]; then
    export CLAUDE_STATUSLINE_HANDOVER=1
    exec bash -c "$own" <<<"$input"
  fi
fi

jq -r --arg home "$HOME" '
  def short: if . == $home or startswith($home + "/") then "~" + .[($home | length):] else . end;
  [
    (.rate_limits.five_hour.used_percentage // empty | "5h: \(round)%"),
    (.rate_limits.seven_day.used_percentage // empty | "7d: \(round)%"),
    (.workspace.current_dir // empty | short),
    (.model.display_name // empty),
    (.context_window.remaining_percentage // empty | "context left: \(round)%")
  ] | join(" | ")' <<<"$input" 2>/dev/null
exit 0
