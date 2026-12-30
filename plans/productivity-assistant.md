# Plan: Mochi as a productivity assistant

Status: Phase 1 is built and the user likes it. Phase 2 is built and waiting for them to try. Phase 3 is
built, and the user confirmed their real events show (2026-12-30); the pop-ups are only tested with made-up events. Phase 0 is
waiting for their yes. Phases 4 and 5 are not started.
Written so a fresh session, on any model, can carry it out without the chat that produced it.

## What the user wants

Mochi should keep them on their main task for most of the day:

- a focus timer (for example 4 hours) that checks in at points they choose (for example every hour)
- while Mochi is closed, a progress bar that fills up, so the main task stays in sight
- the day's schedule from Google Calendar, a plan for the day, and a heads-up before events and for Gmail
- a streamlined panel, because Mochi now does more. They like the notification inbox: simplify it, do not lose it.

![Target look](../design/plan/target-look.png)

The picture is the target. It is drawn by `design/plan/mockup.py`, which has every size in points.

## Before starting

1. Read `CLAUDE.md` (decisions, build, testing). Those decisions stand unless this plan changes them.
2. Run `git status`. If a finished phase is still uncommitted, ask whether to commit it before building on top.
3. Do one phase at a time. End each by showing the user the live window, and let them try it before the next.

Rules that are easy to miss:

- The GitHub repo is public. Commit and push only when the user asks. Never put their real tasks, events or email
  in previews, tests or commits: use made-up samples.
- The user is a designer, not a developer. Use plain words, show pictures, use they/them.
- Only Command Line Tools are installed: no Xcode, and `@State` does not compile. View state lives in `MochiModel`.
- `MOCHI_SNAPSHOT` pictures can differ from the real window. Always check with `MOCHI_LIVESHOT` as well.
- Every rebuild currently makes macOS ask again for Chrome access. Test with throwaway data and rebuild sparingly.
- An idle Mochi must stay under about 1% CPU. Publish a value only when it changes.

## Decisions

| Topic | Decision |
|---|---|
| Calendar | Read Google Calendar through macOS (EventKit) after the user adds their Google account in System Settings. No Google sign-in inside Mochi. |
| Why not Google's own API | Mochi would need a Google Cloud project, and unverified apps are capped at 100 users. Reading Gmail that way also needs Google's verification and a security assessment. Neither suits a small free app. |
| Gmail | Start with the Gmail tab in Chrome, which Mochi can already read. |
| Schedule or tasks? | Google Calendar holds anything with a time. Mochi's list holds tasks. Mochi shows both together. |
| Pop-ups | The list itself still never pops up. Only alerts, focus check-ins and calendar events do. |

## The streamlined panel

One rule: **one bubble, one notepad.**

- **Bubble** (in the garden, beside Mochi): the single most important thing right now, with at most three buttons.
- **Notepad** (below, on hover only): "Needs you", then "Today". An empty "Needs you" section disappears.
- **Pop-ups** show the garden and bubble only.

What the bubble shows, first match wins:

1. a focus check-in or finish
2. an event starting within 10 minutes
3. Claude waiting for an answer, or failed
4. any other new alert
5. the running focus session
6. "All clear!"

While the mouse is on Mochi the bubble must not change by itself, or the user may click the wrong thing.

---

## Phase 0: Stop macOS asking again after every rebuild

Calendar access would add a second question each time, so fix this first.

- macOS ties permissions to an app's signature, and Mochi's changes on every build. Sign with one fixed local certificate.
- Creating a certificate changes the user's keychain: explain it and **ask first**.
- `scripts/build-app.sh` uses the certificate if it exists and otherwise signs as it does now, so other people can still build.
- Unproven: that a self-made certificate is enough. Check that `codesign -d -r- build/Mochi.app` prints the same requirement
  after two different builds, and that Chrome access survives a rebuild. If it does not, undo it, tell the user and move on.

**Done when:** Mochi is rebuilt with a code change and Chrome still works without a new question, or this is ruled out.

## Phase 1: Streamline the panel

- Add a `Headline` type that applies the bubble order above. Keep it a pure function so it can be tested alone.
- Turn the stacked alert bubbles into one-line rows, 27 pt high: small flower icon, title, detail on the right. The alert in
  the bubble is not repeated in the rows. Show three, then "+2 more", which opens the rest.
- Keep everything alerts do today: click to open, snooze, ignore a site, dismiss, nagging, quiet alerts.
- Today: unfinished tasks first. Finished ones fold into the "1 of 4 done" text, and clicking it shows them.
- Move the "Test:" items in Mochi's right-click menu into a submenu, to leave room for settings.
- Files: `IslandView.swift`, `TodayCard.swift` (likely becomes `Notepad.swift`), `MochiModel.swift` for sizes.

**Done when:** panels 2 and 3 of the picture match (without focus controls), every existing alert still works, and hovering
over a pop-up does not move its bubble.

## Phase 2: Focus timer

**Starting:** hovering a task shows a play button. It opens the setup in panel 5: length (25 min, 1 h, 2 h, 4 h, Other) and
check-ins (Off, 30 min, 1 h, Halfway). Remember the last choice. Default: 1 h, with a check-in halfway.

**Closed (panel 1):** the island grows about 8 pt taller. Time left is in the left wing ("2:41", then "41m" under an hour), and
grass grows along the bottom with a flower at each check-in, grey until reached. Widen the wings to fit. If alerts are waiting,
a small lilac dot replaces the number.

**Check-ins (panel 3):** Mochi pops out: "1 hour in! Still on Landing page?"
- *Still on it*: closes, with hearts.
- *I drifted*: "No worries. Back to Landing page?" Never scold.
- No answer for a minute: Mochi goes back in. It does not keep nagging.

**Finish:** "4 hours done!" with *Tick it off*, *+30 min* and *Not finished*.

**While focusing:**

| Alert | What happens |
|---|---|
| Claude waiting or failed | pops out as usual |
| Calendar event | pops out as usual |
| Claude finished, Chrome, Grok, Duet, Gmail | listed quietly, no pop-up, no quack, until the focus ends or is paused |

**Engine:** new `Focus.swift`. A plain struct holding the task, start, length, check-ins, pauses and which check-ins have fired,
with functions that take `now`. Save it to `focus.json` beside `tasks.json`, so quitting or a crash does not lose it.
- Going to sleep pauses the timer. On waking, Mochi asks whether to carry on.
- Several check-ins missed at once become one.
- Deleting or ticking the focused task ends the session.
- `MOCHI_FOCUS_SPEED=60` runs time 60 times faster for testing.

**Done when:** a sped-up 4 h session shows three check-ins and a finish, the bar matches the time, quitting halfway and
reopening keeps the right time, and idle CPU is still low.

## Phase 3: Google Calendar

**The user does this once** (walk them through it, and check the wording on their Mac). Step 1 is already done
(checked 2026-12-30):
1. System Settings → Internet Accounts → add Google, with Calendars on.
2. Calendar app → Settings → Accounts → set the Google account to refresh as often as it offers.
3. Allow Mochi to see calendars when macOS asks.

**Build:** new `CalendarWatcher.swift` using EventKit with full access, and `NSCalendarsFullAccessUsageDescription` in the
Info.plist that `scripts/build-app.sh` writes.
- Today's timed events join the "Today" section in time order, above tasks. Past ones drop off. All-day events are one quiet line.
- Pop out 10 minutes before and again at the start (panel 4). *Join* appears only when the event has a video link.
- Take links only from known hosts over https (Meet, Zoom, Teams). Event text can come from strangers: show it, never act on it.
- Skip declined and cancelled events. A right-click menu chooses which calendars count.
- A focus session that runs into an event says so before starting, then pauses when a **meeting** starts. Changed while
  building: the user also puts work blocks in their calendar, so those offer to start a focus instead of pausing one.
- Reload when EventKit says something changed, and every 5 minutes.
- `MOCHI_CALENDAR=<file.json>` supplies made-up events for tests and previews.
- Calendar alerts need a new flower colour: add the row in `design/export_sprites.py` and `Source` in the same order.

**Known limit:** macOS fetches Google changes every few minutes rather than instantly, so an event added at the last minute
can appear late. Tell the user.

**Checked on the user's Mac, 2026-12-30:** the Google account refreshed every 15 minutes, which is why changes looked missing.
It was set to every minute the same day, with their yes.
Tasks given a time in Google Calendar do arrive in Apple Calendar, as ordinary timed blocks. Call EventKit's
`refreshSourcesIfNecessary()` when the user hovers and every few minutes; macOS may ignore it, so the account setting still
matters. Claude's Google Calendar connector is not a live link: only Claude can use it, not Mochi.

**Done when:** a real event made in Google Calendar shows in Mochi and pops out before it starts, and Mochi still works
normally if access is refused.

## Phase 4: Plan my day

- Each task can have a length (15 min to 4 h). Tasks without one count as 30 min.
- **Plan my day** (panel 6) puts unfinished tasks, in list order, into the free time between events within working hours, with
  a 10-minute gap after events. Long tasks split around events. Whatever does not fit is listed as "Not today".
- No AI is needed: this is a small, testable function in `DayPlanner.swift`.
- The user can drag to reorder, then choose *Looks good*. When a planned block begins, Mochi offers to start its focus session.
- Optional, off by default: write the blocks to a Google calendar the user picks, so they show on their phone. Check first that
  macOS can write to that calendar. Only ever change or delete events Mochi created.

**Done when:** a made-up day with two events and four tasks gives a sensible plan with no overlaps.

## Phase 5: Gmail

**5a, simple:** recognise `mail.google.com` tabs and show "Gmail · 2 new" with its own flower. Works only while a Gmail tab is
open. It knows how many are new, not who they are from, and it counts every unread email, newsletters included.

**5b, optional and smarter:** a scheduled Claude task reads Gmail through the user's existing connector, picks out email that
really needs them, and drops a file in Mochi's inbox folder (format in `Inbox.swift`). It uses some of their Claude plan, and
subject lines would be shown on screen. Ask before setting it up.

**Done when:** a new email makes one gentle bubble, and clicking it opens Gmail.

## Finishing each phase

- Test the logic alone, then take `MOCHI_LIVESHOT` pictures, then let the user try it.
- Update `README.md`, `CLAUDE.md`, `PLAN.md` and the pictures in `preview/`. Keep the README's privacy section true: Mochi
  itself still makes no network connections.

## Not in this plan

Watching which apps or sites the user drifts to, an iPhone version, sharing with a team, and a ready-made download.

## To confirm with the user (defaults apply if they have no preference)

1. **Sound at check-ins:** one soft quack at each check-in and at the finish. Until now Mochi has only quacked when nagging.
2. **What may interrupt a focus:** only Claude questions or failures, and calendar events.
3. **Working hours:** 9:30 am to 7:00 pm, weekdays.
4. **Planned blocks:** stay in Mochi, not written to Google Calendar.
