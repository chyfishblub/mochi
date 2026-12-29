#!/bin/bash
# Tells Claude Code to let Mochi know when a session needs you, finishes or fails.
# Adds Mochi's hook to ~/.claude/settings.json, keeping everything already there and a backup.
# Safe to run again. Undo with: scripts/connect-claude.sh --remove
set -euo pipefail
HOOK="$(cd "$(dirname "$0")/.." && pwd)/hooks/claude-hook.sh"
SETTINGS="$HOME/.claude/settings.json"

mkdir -p "$HOME/.claude"
[ -e "$SETTINGS" ] || echo '{}' >"$SETTINGS"
/usr/bin/jq -e 'type == "object"' "$SETTINGS" >/dev/null || { echo "$SETTINGS is not valid JSON, so nothing was changed."; exit 1; }
cp "$SETTINGS" "$SETTINGS.before-mochi-$(date +%Y%m%d-%H%M%S)"

TMP="$(mktemp "$HOME/.claude/.mochi.XXXXXX")"
/usr/bin/jq --arg hook "'$HOOK'" --arg remove "${1:-}" '
  def ours: (.command // "") | test("/hooks/claude-hook\\.sh\u0027?$");
  def entry(m): (if m == "" then {} else {matcher: m} end) + {hooks: [{type: "command", command: $hook, timeout: 5}]};
  # Take out any earlier Mochi entry first, so running this twice does not add it twice.
  .hooks = ((.hooks // {}) | map_values(map(.hooks |= map(select(ours | not))) | map(select(.hooks | length > 0)))
            | with_entries(select(.value | length > 0)))
  | if $remove == "--remove" then .
    else reduce (["Notification", ""], ["Stop", ""], ["StopFailure", ""], ["UserPromptSubmit", ""], ["SessionEnd", ""],
                 ["PostToolUse", "*"], ["PreToolUse", "AskUserQuestion|ExitPlanMode"]) as $e
      (.; .hooks[$e[0]] += [entry($e[1])]) end
  | if .hooks == {} then del(.hooks) else . end
' "$SETTINGS" >"$TMP"
cat "$TMP" >"$SETTINGS"   # keeps the file's permissions, and a symlink stays a symlink
rm -f "$TMP"
if [ "${1:-}" = "--remove" ]; then echo "Mochi is disconnected from Claude Code."
else echo "Mochi is connected to Claude Code. New sessions will tell Mochi when they need you."; fi
