# Mochi

Mochi is a doodle duck that lives in the Mac notch and tells Fish when something
on the laptop needs attention. Clicking a bubble jumps to the thing that needs them.

## Decisions (made by the user, do not re-ask)

- **Character:** a little doodle duck named Mochi. Hand-drawn look, wobbly lines.
- **Home:** the notch, Dynamic Island style. Idle = tiny peek (head and eyes only).
  On a screen without a notch it sits at the top centre. It follows the screen in use.
- **Watches:** Claude sessions (waiting for an answer, finished, errored),
  Chrome tabs, and the Grok Mac app. Not chat/mail apps, not the terminal.
- **Pushiness:** gentle first, then nags. First bubble is silent. If ignored for a
  few minutes Mochi flaps, bounces and quacks softly. Sound on nag only.
- **Quiet:** right-click a bubble to snooze that one item (10 min / 1 hour).
  No global quiet mode, no Focus-mode syncing.
- **Hover** over Mochi to see everything still waiting.

## Tech

- Native Swift + SwiftUI, built with Swift Package Manager. Xcode is not installed,
  only Command Line Tools, so there is no .xcodeproj.
- Build and run: `scripts/build-app.sh` then `open build/Mochi.app`.
- Starts at login via a LaunchAgent (`scripts/install-login-item.sh`, undo with `--remove`).
  It runs build/Mochi.app in place, so after a rebuild restart it with
  `launchctl kickstart -k gui/$(id -u)/local.mochi.duck`.
- Test without real sources: right-click the duck for fake alerts, or launch with
  `MOCHI_DEMO=1` (fires two fake alerts) and `MOCHI_NAG_DELAY=8` (nag after 8 s).
- The island is one fixed-size transparent panel above the menu bar. A 10 Hz timer
  checks the mouse position to drive hover and click-through. Do not resize the panel.

## Plan

See PLAN.md. Phases end in something the user can try.
