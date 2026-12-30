# Mochi

Mochi is a pixel duck that lives in the Mac notch and tells you when something
on the laptop needs attention. Clicking a bubble jumps to the thing that needs them.

## Decisions (made by the user, do not re-ask)

- **Character:** Mochi, a pixel-art yellow duckling ("Butterbean") wearing an upside-down
  purple flower as a hat. Chosen over a mallard, a pink duck and three swans (see `design/`).
- **Look:** pixel art. The open panel is a misty green meadow in a black frame; bubbles are
  cream with a pixel outline and lilac edge; text stays in a clear rounded font.
- **Quack:** the real recording the user chose, public domain (`Resources/CREDITS.md`).
- **Home:** the notch, Dynamic Island style. Idle = tiny peek (head and eyes only).
  On a screen without a notch it sits at the top centre. It follows the screen in use.
- **Watches:** Claude sessions (waiting for an answer, finished, errored),
  Chrome tabs, the Grok Mac app, and the Mac's calendar. Not chat/mail apps, not the terminal.
- **Pushiness:** gentle first, then nags. First bubble is silent. If ignored for a
  few minutes Mochi flaps, bounces and quacks softly. Sound on nag only.
- **Quiet:** right-click a bubble to snooze that one item (10 min / 1 hour).
  No global quiet mode, no Focus-mode syncing.
- **Today's list:** kept in Mochi itself, not Reminders. Shown on hover only: no pop-ups, no
  nagging. Unfinished tasks move to the next day with a note of how long they have waited.
- **Hover** over Mochi to see everything still waiting.
- **One bubble, one notepad:** the bubble holds only the most important thing (a focus question,
  then a calendar event about to start, then Claude waiting or stuck, then the newest). The notepad below shows on hover only: "Needs you", then "Today".
  Things that pop out by themselves show the garden and bubble alone.
- **Focus:** one soft quack at each check-in and at the finish. An unanswered check-in goes away after
  a minute. Never scold for drifting.
- **Calendar:** read through the Mac's Calendar app, never written to. Pops out 10 minutes before an event
  and at the start, silently.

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

- Art is generated: edit `design/mochi_pixels.py` / `design/export_sprites.py`, then run
  `python design/export_sprites.py` (needs Pillow). Row and column order must match
  `Sources/Mochi/Sprites.swift`. Preview without a window: `MOCHI_SNAPSHOT=<folder>`.
  Always check the real window too: `MOCHI_LIVESHOT=<folder>` (the two can differ).
- No `@State`: its macro plugin needs full Xcode. Keep view state in MochiModel.

- `Headline.swift` picks what the bubble says. While the mouse is on Mochi the bubble holds still, so
  a click cannot land on something that just swapped in.
- `Notepad.swift` is the list under the garden, `Tasks.swift` saves it and rolls it over. The garden has
  a fixed height and the notepad's height is worked out, not measured, because it decides where clicks land. The panel takes the keyboard only
  while a task is being typed. Previews never load the user's own list. To test typing live, set
  `MOCHI_TASKS=<throwaway file>` together with `MOCHI_LIVESHOT`.

- Focus timer: `Focus.swift` is the session as a plain struct (every function takes `now`),
  `MochiModel+Focus.swift` what Mochi asks and how answers work, `FocusViews.swift` the grass bar and setup.
  Saved in `focus.json` beside `tasks.json`. While it runs, only calendar events and Claude waiting or
  failed may pop out, and only Claude may nag or quack. `MOCHI_FOCUS_SPEED=60` runs a minute per second. The live window test clicks through a whole session
  when `MOCHI_TASKS` is set.

## Where alerts come from
- **Claude sessions:** `hooks/claude-hook.sh` drops files in the inbox folder (`Inbox.swift`).
- **Chrome tabs:** `ChromeWatcher.swift` reads tab titles every 3 s through Chrome's scripting
  support and looks for unread counts like "(3)". No extension. macOS asks once, and again after
  every rebuild because the app is ad-hoc signed. Only a count that goes up makes a bubble.
- **Calendar:** `CalendarWatcher.swift` copies events out of EventKit into `DayEvent`, read only.
  `MochiModel+Calendar.swift` decides what is listed and when it pops out (10 minutes before, and at the
  start; never nags or quacks). An event with guests or a call link is a meeting and pauses a focus session.
  Anything else is the user's own block, which offers to start one instead. Join links only from the hosts
  in `MeetingLink`, because event text can come from strangers. `MOCHI_CALENDAR=<file.json>` supplies
  made-up events. Never put the user's real events in tests, previews or commits.
- **Grok Bot and Claude Duet apps:** `BadgeWatcher.swift` reads their Dock badges. Duet's bundle
  ID is undocumented, so it is matched by name. Duet on the web is a Chrome tab at claude.ai/duet.
- Testing: `open --env MOCHI_LOG=<file> build/Mochi.app` notes what the watchers see.

## Plan

See PLAN.md. Phases end in something the user can try.
