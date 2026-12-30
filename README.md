# Mochi

A pixel duckling in a flower hat who lives in your Mac's notch and tells you when something needs you.
Mochi shows the most important thing in one bubble, and a click takes you straight there.
Hover over the duck for everything else that's waiting, today's events and your tasks.
Pick a task and Mochi keeps you on it with a focus timer.

![Mochi's bubble, with a notepad below listing what needs you and today's tasks](preview/11-today.png)

## What Mochi watches

| | Mochi notices when | A click opens |
|---|---|---|
| **Claude Code sessions** | Claude has a question, finishes, or hits a problem | The Claude app or your terminal |
| **Chrome tabs** | The unread number in a tab's title goes up, like "(3) Slack" | That exact tab |
| **Grok Bot** | Its Dock badge goes up | Grok Bot |
| **Claude Duet** | Its Dock badge, or the number on its Chrome tab, goes up | Claude Duet |
| **Your calendar** | An event is 10 minutes away, and again when it starts | The video call, or Calendar |

Mochi is gentle first: a silent bubble. Ignore it for three minutes and Mochi flaps and quacks.
Calendar events are only ever a silent bubble.
The bubble shows an event that is about to start first, then Claude questions and problems, then whatever is newest. Use its buttons to open, snooze or
dismiss it. Right-click a bubble or a line under **Needs you** to snooze it or ignore that website.
On a screen without a notch, Mochi sits at the top centre.

![Mochi's twelve actions](design/mochi-final.gif)

## Today's list

Hover over Mochi to see your tasks for the day. Click **Add a task**, type, and press Return. Click a task to tick it off,
or right-click it to edit it, move it to the top or delete it. Unfinished tasks move to the next day and show how long
they've been waiting. Finished ones fold into the "1 of 4 done" line (click it to see them) and clear overnight.
Mochi never nags about the list.

## Focus timer

Hover over a task and press its play button. Pick how long, and how often Mochi should check you're still on it.
While Mochi is closed, the time left sits beside the notch and grass grows along the bottom, with a flower at each check-in.

While you focus, only calendar events and Claude questions or problems pop out. Everything else is listed quietly. Mochi quacks once at
each check-in and at the finish, and pauses if your Mac sleeps.

![A focus session with its check-ins](preview/14-focus-open.png)

## Your calendar

Today's events sit above your tasks. Mochi reads them from the Mac's Calendar app, so anything synced there shows up,
Google Calendar included. For Google, set **Calendar → Settings → Accounts → Refresh Calendars** to *Every minute*,
or new events can take 15 minutes to arrive.

Time you blocked for yourself has a play button that starts a focus session for the time that is left.
A meeting (an event with guests or a video link) pauses the session when it starts.
Right-click the duck and open **Calendars** to choose which ones count.

![Today's events above the tasks](preview/18-calendar.png)

## Install

You need macOS 15 or later and Apple's Command Line Tools (`xcode-select --install`). Xcode is not needed.

```bash
git clone https://github.com/chyfishblub/mochi.git
cd mochi
scripts/build-app.sh
open build/Mochi.app
```

macOS asks once whether Mochi may control Google Chrome. That is how it reads tab titles and jumps to a tab.
It also asks whether Mochi may see your calendar; say no and everything else still works.
It asks again after each rebuild.

Then, if you like:

```bash
scripts/connect-claude.sh       # let Claude Code sessions tell Mochi when they need you
scripts/install-login-item.sh   # start Mochi when you log in
```

Both can be undone with `--remove`. Keep the folder where it is, because both point to it.

To try Mochi without waiting for a real alert, hover over the notch, right-click the duck and pick a **Test** option.

## Privacy

Mochi makes no network connections and has no analytics. Chrome tab titles and addresses are read every three seconds
and kept only in memory, and incognito windows are skipped. The Claude hook passes on what happened and the project's
folder name, not your conversation. Calendar events are read but never changed or saved.
Your task list is a small file in `~/Library/Application Support/Mochi`.

## Limits

- Websites that do not put an unread number in the tab title are not noticed.
- Grok Bot and Claude Duet have been tested with a stand-in app, not yet with real messages.
- The Dock badge is read from macOS's `lsappinfo` tool, whose output Apple could change.

## Make it your own

The art is drawn by code in `design/`, so you can change the duck, the hat or the garden and export it again.
Other apps can send Mochi alerts by dropping a small JSON file in its inbox folder: see `Sources/Mochi/Inbox.swift`.
`CLAUDE.md` explains how the project works, for people and for AI coding tools.

## Credits and licence

The code is open source under the [MIT licence](LICENSE).
Mochi's character and art are under [CC BY-NC 4.0](LICENSE-ART.md): share and remix them with credit, but not commercially.

The quack is a public domain recording: see [Resources/CREDITS.md](Resources/CREDITS.md).
Built with [Claude Code](https://claude.com/claude-code).

Mochi is an independent project, not affiliated with or endorsed by Anthropic, Google, xAI or Cursor.
Their product names are trademarks of their owners.
