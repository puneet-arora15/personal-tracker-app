# Tracker — native iOS app

SwiftUI app for the [personal tracker](https://tracker.puneet.org.uk): your day's schedule, gym logging, tasks, insights — with a **Dynamic Island / Lock Screen Live Activity**, **notifications through the day**, and a **Plan chat** that rewrites the schedule when you ask.

Built with [xtool](https://xtool.sh), so you build, sign and install from Linux. No Xcode, no macOS runner.

| Tab | |
|---|---|
| **Today** | Week strip · a **Now** card with a live countdown · progress ring, water, weigh-in · tasks planned for the day · the timeline. Tap a block to tick items or log the workout; edit, add or delete blocks; reset a day to the template |
| **Plan** | Chat with Claude about the day: *"move the gym to 6pm tomorrow"*, *"free up 2–4"*, *"make today lighter"*. It proposes a list of changes; you tap **Apply** |
| **Tasks** | Overdue / today / upcoming / someday, due dates, priority |
| **Insights** | Workouts, streak, PRs, volume, consistency, hydration, weight |
| **More** | Activity log (copy for the weekly review) and Settings |

## Install on your iPhone (from Linux)

1. Install xtool and its iOS SDK once: <https://xtool.sh/documentation/xtooldocs/installation-linux> (`xtool setup` — this step needs an `Xcode.xip` download from Apple).
2. Edit `bundleID` in `xtool.yml` to something unique to you (free Apple IDs need an id nobody else has used).
3. Phone: Settings → Privacy & Security → Developer Mode on. Plug it in.
4. `xtool dev` — builds the app **and** the Live Activity extension, signs them with your free Apple ID, installs.
5. Open the app → sign in with your email and password. Sign-in needs the Firebase settings in the server's `.env`; the `personal-tracker` README has the steps. An API key still works: tap **Use an API key instead**.

Free Apple ID limits: the app stops launching after **7 days** (run `xtool dev` again to refresh), and the Live Activity extension uses a second App ID (the free account allows 10 new App IDs a week).

> **First build — read this.** This code was written on Linux without Xcode or the iOS SDK. The logic layer (`TrackerCore`, 107 tests) is compiled and tested, and `AppModel` + the services were type-checked against stand-ins for Apple's frameworks, but the **SwiftUI views and the widget have only been syntax-checked**. Expect a few compile errors on the first `xtool dev`. They will be small (a modifier or label); paste them to Claude and they get fixed quickly.

## Server setup

The app talks to your tracker server's `/api` with the same `TODO_API_KEY` bearer key as before. Out of the box it supports everything except **Plan chat's schedule changes** — until the backend work in [`docs/BACKEND_AGENT_README.md`](docs/BACKEND_AGENT_README.md) is done, Plan chat turns your message into tasks and schedule edits you make by hand (Today → block → pencil) still work, through the existing endpoints. Settings → Server shows which features your server has.

## Dynamic Island and notifications — what to expect

- **Notifications** are scheduled on the phone from your schedule: a heads-up before each block (lead time is configurable) listing what's left to tick, plus an evening check-in. They need no push server. Buttons: **Mark done** (ticks what's still open) and **Snooze 10 min**. They re-plan whenever you open the app or tick something.
- **Live Activity** shows what's on now with a live countdown, what's next, tasks done and water. The gym **rest timer** also appears in the Island.
- iOS only lets an app *start* a Live Activity while it is in the foreground, and only update it while the app is running. So the app starts it when you open it and refreshes it whenever it runs (opening, ticking, confirming a set, a notification button). If you don't touch the phone between two blocks the activity goes stale at the block's end and says "Open Tracker to refresh". **Fully automatic updates need push (APNs), which needs the paid $99 Apple account** — the backend README describes it (§8); the app is ready for it once you want it.

## Project layout

```
Package.swift, xtool.yml, Support/*.plist     app + widget extension (xtool)
Packages/TrackerCore/                          all the logic — pure Swift, tests run on Linux
  Models, DayPlan, ScheduleEditor, PlanOp      the schedule rules and chat operations
  APIClient, PlanApplier                       server client; applies ops via existing endpoints
  NotificationPlanner, LiveActivityState       what to notify / show, as plain testable data
Sources/Tracker/                               SwiftUI app (AppModel, Services, Views)
Sources/TrackerWidget/                         Live Activity / Dynamic Island UI
docs/                                          BACKEND_AGENT_README.md, schedule-editor-vectors.json
```

## Tests (all on Linux)

```
cd Packages/TrackerCore && swift test       # 97 unit tests (real server responses are fixtures)
scripts/contract-test.sh                     # + 11 tests against your REAL backend on a temp database
```
Needs Swift 6.1 (`swift.org`) and, for the contract tests, Node and the backend repo at `../personal-tracker` (or `TRACKER_DIR=…`).

The contract tests drive the real server through the same code the app uses: add/split/move/delete blocks, ticks, gym validation, to-dos, weight, stats, wrong key, and "plan endpoints not built yet".

## Safety

Nothing changes on the server until you tap **Apply** in Plan chat. Manual edits are the same operations. Block deletes can't touch the Sleep blocks.

You sign in with Firebase (email and password). The password goes to Firebase only; the server then gives this phone its own key, which is kept in the Keychain, never copied to another phone and never written to local preferences. **More → Devices** lists signed-in phones, revokes them, and makes keys for Siri and Google Home that can only add to-dos. A pasted shared API key is also kept in the Keychain, falling back to local preferences if the Keychain refuses on a sideloaded build.
