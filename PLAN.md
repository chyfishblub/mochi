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

## Phase 3: Chrome tabs — done, tested live (unread noticed, click lands on the exact tab)
Reads unread counts in tab titles through Chrome's scripting support instead of an extension:
one Allow click, and it covers every Chrome profile. Sites can be ignored by right-click.
Limit: sites that do not put a count in the tab title are not seen.

## Phase 4: Grok and Claude Duet — built, needs a real message to confirm
Grok Bot ("com.anysphere.sand") and the Claude Duet Mac app are watched through their Dock
badges, tested with a stand-in app. Duet is not installed on this Mac; if used in Chrome it
relies on the tab title showing a count, which is unconfirmed.

## Phase 5: Daily-life polish
Start at login: done (scripts/install-login-item.sh, LaunchAgent `local.mochi.duck`).
Still to do: tune nag timing after a few days of real use.

## Phase 6: Today's list — done
Tasks for the day under the garden, shown on hover. Carries unfinished tasks over.

## Next: Mochi as a productivity assistant — in progress
Done: the streamlined panel (liked by the user). Calendar built, and their real events show. Focus timer built, waiting for their verdict.
Skipped for now: the signing certificate (the user has not said yes).
Still to do: day planning, Gmail.
See plans/productivity-assistant.md and design/plan/target-look.png.
