#!/bin/bash
# Claude Code hook: tells Mochi when a Claude session needs you, finished, or failed.
# Reads the hook event JSON on stdin and drops a small file in Mochi's inbox.
# It never prints anything and always exits 0, so it cannot affect Claude.

INBOX="$HOME/Library/Application Support/Mochi/inbox"
STATE="$HOME/Library/Application Support/Mochi/state"
input=$(cat)

# Only sessions a person is sitting in front of, not scripted/SDK runs.
case "${CLAUDE_CODE_ENTRYPOINT:-cli}" in sdk-*) exit 0 ;; esac
[ -d "$INBOX" ] || exit 0   # Mochi has never run: nothing to tell.
mkdir -p "$STATE" 2>/dev/null

IFS=$'\x1f' read -r event session cwd ntype <<<"$(/usr/bin/jq -r \
  '[.hook_event_name // "", .session_id // "", .cwd // "", .notification_type // ""] | join("\u001f")' \
  <<<"$input" 2>/dev/null)"
[ -n "$event" ] && [ -n "$session" ] || exit 0

key="claude:$session"
marker="$STATE/$session.waiting"

write() { # write <json>
  local name="$(date +%s)-$$-$RANDOM"
  printf '%s' "$1" >"$INBOX/.$name.tmp" && mv "$INBOX/.$name.tmp" "$INBOX/$name.json"
}

clear_alert() {
  write "$(/usr/bin/jq -nc --arg key "$key" '{action:"clear", key:$key}')"
  rm -f "$marker"
}

add_alert() { # add_alert <title> [kind: waiting, finished or failed]
  local detail url="" bundle="" app=""
  detail=$(basename "$cwd")
  case "$detail" in scratch-*|"") detail="Untitled session" ;; esac

  if [ -n "$CLAUDE_CODE_HOST_SESSION_ID" ]; then
    # Running inside the Claude desktop app: link straight to this session.
    url="claude://code/continue?session=$CLAUDE_CODE_HOST_SESSION_ID"
    app="com.anthropic.claudefordesktop"
  else
    case "$TERM_PROGRAM" in
      Apple_Terminal) bundle="com.apple.Terminal" ;;
      iTerm.app) bundle="com.googlecode.iterm2" ;;
      vscode) bundle="com.microsoft.VSCode" ;;
      ghostty) bundle="com.mitchellh.ghostty" ;;
      WarpTerminal) bundle="dev.warp.Warp-Stable" ;;
    esac
    app="$bundle"
  fi

  write "$(/usr/bin/jq -nc --arg key "$key" --arg title "$1" --arg kind "${2:-waiting}" --arg detail "$detail" \
    --arg url "$url" --arg bundle "$bundle" --arg app "$app" \
    '{action:"add", key:$key, source:"claude", kind:$kind, title:$title, detail:$detail}
     + (if $url != "" then {url:$url} else {} end)
     + (if $bundle != "" then {bundleID:$bundle} else {} end)
     + (if $app != "" then {sourceApp:$app} else {} end)')"
}

case "$event" in
  Notification)
    case "$ntype" in
      permission_prompt|worker_permission_prompt) add_alert "Claude needs your approval"; touch "$marker" ;;
      agent_needs_input|elicitation_dialog) add_alert "Claude is waiting for you"; touch "$marker" ;;
    esac ;;
  PreToolUse)   # only wired up for the tools that ask you something
    add_alert "Claude asked you a question"; touch "$marker" ;;
  PostToolUse)  # Claude is working again, so any "waiting" bubble is stale
    [ -e "$marker" ] && clear_alert ;;
  Stop)
    rm -f "$marker"; add_alert "Claude finished a task" finished ;;
  StopFailure)
    rm -f "$marker"; add_alert "Claude hit a problem" failed ;;
  UserPromptSubmit|SessionEnd)
    clear_alert ;;
esac
exit 0
