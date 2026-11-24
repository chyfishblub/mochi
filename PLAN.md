# Mochi plan

## Phase 0: Project setup — done
Folder, git repo, CLAUDE.md, this plan.

## Phase 1: Mochi itself, with fake alerts — built, awaiting the user's verdict
Notch island, duck peeking/blinking, bubbles, nag (flap, bounce, quack), hover stack,
right-click snooze, fake alerts from the duck's right-click menu.
Done when: the user likes how Mochi looks and behaves.

## Phase 2: Claude sessions — hook installed, needs real-world confirmation
hooks/claude-hook.sh is registered in ~/.claude/settings.json (backup: settings.json.before-mochi).
It writes to Mochi's inbox folder; see Sources/Mochi/Inbox.swift. Unproven: whether
`claude://code/continue?session=<id>` lands on the exact session.
Claude Code hooks (Notification, Stop, error) tell Mochi a session is waiting,
finished or errored. Clicking opens that session, or at least the Claude app.
Done when: a real session in another window makes Mochi pop and the click lands there.

## Phase 3: Chrome tabs
Small extension reports tabs that want attention; click jumps to the exact tab.
Done when: a background tab getting an unread count triggers a bubble.

## Phase 4: Grok Mac app
Detect a reply finishing while the user is elsewhere. Experimental: no official signal.
Note: the installed "Grok Bot.app" has bundle id `com.anysphere.sand`. Confirm with
the user that this is the app they mean before building on it.
Done when: reliable, or a simpler fallback is agreed.

## Phase 5: Daily-life polish
Start at login: done (scripts/install-login-item.sh, LaunchAgent `local.mochi.duck`).
Still to do: tune nag timing after a few days of real use.
