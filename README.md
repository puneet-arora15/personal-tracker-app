# Tracker — native iOS app

SwiftUI app for the [personal tracker](https://tracker.puneet.org.uk): your day's schedule, gym logging, tasks, insights — with a **Dynamic Island / Lock Screen rest timer**, **notifications through the day**, and a **Plan chat** that rewrites the schedule when you ask.

Built with [xtool](https://xtool.sh), so you build, sign and install from Linux. No Xcode, no macOS runner.

| Tab | |
|---|---|
| **Today** | Week strip · a **Now** card with a live countdown · progress ring, water, weigh-in · tasks planned for the day · the timeline, where time with nothing planned shows as **Free time**: tap it to plan a task that fits or add a block. **What now?** shows one task to start, picked to fit the time left, with a timer (inside the app, plus one notification when it ends). **I'm behind** asks the Plan chat for a new plan for the rest of the day. Tasks from earlier days come up once a day, one at a time. Tap a block to tick items or log the workout; edit, add or delete blocks; reset a day to the template |
| **Plan** | Chat with Claude about the day: *"move the gym to 6pm tomorrow"*, *"free up 2–4"*, *"make today lighter"*. It proposes a list of changes; you tap **Apply**. The microphone button dictates a message, for example a list of to-dos. Say *"remember that…"* to save a planning rule, or edit them in **More → My rules**. The camera button sends a photo of a schedule you wrote on paper: Claude lists what it read and proposes the changes. The photo goes to Claude (Anthropic) through your server, which doesn't keep it |
| **Tasks** | From earlier / today / upcoming / someday, due dates, priority. A task can have small steps with minutes; **Break it down** asks Claude to suggest them, and nothing is saved until you tap Save |
| **Insights** | Workouts, streak, PRs, volume, consistency, hydration, weight |
| **More** | Activity log (copy for the weekly review), planning rules, bedtime and alarm, and a screen each for notifications, the Lock Screen widget, the rest timer, Apple Health, Siri to-dos, devices and About |

## Install on your iPhone (from Linux)

1. Install xtool and its iOS SDK once: <https://xtool.sh/documentation/xtooldocs/installation-linux> (`xtool setup` — this step needs an `Xcode.xip` download from Apple).
2. Edit `bundleID` in `xtool.yml` to something unique to you (free Apple IDs need an id nobody else has used).
3. Phone: Settings → Privacy & Security → Developer Mode on. Plug it in.
4. `xtool dev` — builds the app **and** the Live Activity extension, signs them with your free Apple ID, installs.
5. Open the app → sign in with your email and password. Sign-in needs the Firebase settings in the server's `.env`; the `personal-tracker` README has the steps.

Free Apple ID limits: the app stops launching after **7 days** (run `xtool dev` again to refresh), and the Live Activity extension uses a second App ID (the free account allows 10 new App IDs a week).

> **First build — read this.** This code was written on Linux without Xcode or the iOS SDK. The logic layer (`TrackerCore`) is compiled and tested, and `AppModel` + the services were type-checked against stand-ins for Apple's frameworks, but the **SwiftUI views and the widget have only been syntax-checked**. Expect a few compile errors on the first `xtool dev`. They will be small (a modifier or label); paste them to Claude and they get fixed quickly.

### Apple Health and signing

Health access depends on what signs the app. It works with a free Apple ID, last confirmed in December 2026 on a phone where the app is installed with Sideloadly. If a signing tool drops it, **More → Apple Health** says "Missing com.apple.developer.healthkit entitlement". Then let xtool do the signing, as described for Sideloadly [below](#lock-screen-widget).

## Server setup

The app talks to your tracker server's `/api` at `https://tracker.puneet.org.uk`, set by `AppModel.server`. The server makes every schedule change, so it needs `/api/plan/apply`; every server version you can sign in to has it. **More → About** shows whether planning chat is set up.

## Lock Screen widget

Shows what's on now, when it ends, and what's next. To add it: touch and hold the Lock Screen → **Customise** → the area under the clock → **Tracker**. The wide one shows now and next; the one beside the date shows one line.

- It moves from block to block by itself, with the app closed, for today and the next two days. Changes made elsewhere show after the app next opens or refreshes in the background. When those days run out without either, it says "Open the app to update".
- Once it has drawn your schedule, it **replaces the block reminders**. Bedtime and the evening check-in still notify. Turn that off, or see whether the widget is working, in **More → Lock Screen widget**.
- It gets the schedule through an App Group, which needs **xtool 1.25.0 or newer** (`xtool --version`) with a free Apple ID. Older versions leave the group out without an error, and that screen then says "Can't share the schedule". **Diagnose Live Activity**, in **More → Rest timer**, shows which group the app was signed with. The first `xtool dev` with it can fail while registering the group, because released xtool versions (up to 1.26.0) register it for the app and the widget at the same time ([fixed after that](https://github.com/xtool-org/xtool/pull/551)). Run it again without changing the group name.
- **Sideloadly** is reported to leave App Groups out with a free Apple ID. The app then tries to share the schedule through the Keychain, if the signing allows it. If the screen still says "Can't share the schedule", let xtool do the signing: install with `xtool dev`, or run `xtool dev build --sign --ipa` and install `xtool/Tracker.ipa` in Sideloadly with Signing Mode set to Normal Install.

## Dynamic Island and notifications — what to expect

- **Notifications** are scheduled on the phone from your schedule: a heads-up before each block (lead time is configurable) listing what's left to tick, plus bedtime and an evening check-in. Blocks of two hours or more (work) and sleep always notify; shorter ones only when there is something to tick, unless you include them in **More → Notifications**. The Lock Screen widget replaces the block ones once it works. They need no push server. Buttons: **Mark done** (ticks what's still open, shown when there is something to tick) and **Snooze 10 min**. They re-plan whenever you open the app or tick something, and in the background when iOS wakes the app (no sooner than hourly; iOS decides, and may not at all, for example after you swipe the app away or with Background App Refresh off). **More → Notifications** shows the last background run. While the server can't be reached, reminders already planned stay.
- **Live Activity** is only the gym **rest timer**: it appears when you confirm a set and counts down to the next one.
- iOS only lets an app end a Live Activity while the app is running. If the phone is locked when a rest ends, the activity changes to "Rest over" and goes away the next time you open the app (or swipe it off).

## Bedtime and wake-up alarm

**More → Bedtime and alarm**. Apps can't change Apple's Sleep Schedule, so the tracker runs its own:

- **Wake-up alarm** (iOS 26, off until you turn it on): rings for the first block of each day, through silent mode and Focus, and moves when the plan changes. There is no snooze, and no alarm on a day when nothing starts before noon. Turn off the alarm in Apple's Sleep Schedule so you don't get two.
- **Wind-down reminder**: a notification before bedtime, 30 minutes unless you change it. Bedtime is the one in the schedule, or earlier when the next day starts too soon for your sleep goal.

To change either time, ask in the **Plan** tab, for example "bed by 11 and up at 6 tomorrow" or "from Monday". Claude proposes the new times and moves the rest of the day to fit; after you tap **Apply**, the alarm, reminder and Lock Screen widget follow. The schedule doesn't mark which blocks are fixed, so check what it wants to move.

The app sets alarms for today and the next seven days each time it refreshes. Days it hasn't loaded yet get your usual time. If the app isn't opened for a week, which includes a free Apple ID install that has expired, the alarms run out.

The alarm needs no special entitlement, only your permission, so Sideloadly's normal mode should be enough. **Test the alarm** on that screen checks it. This has not been confirmed on a phone yet.

## Adding to-dos with Siri

1. In Apple's Reminders app, make a list called **To Do** and, if you like, one called **Groceries**. Other spellings work too, such as "Todo" and "Grocery list".
2. In this app, turn on **More → Siri to-dos → Import from Reminders** and allow access.
3. Say *"Hey Siri, add call mum to my To Do list"* or *"add milk to my Groceries list"*. It becomes a to-do the next time you open the app, with its date, time, notes and priority.

Groceries go in a **Groceries** section on the Tasks tab, which the app makes when needed.

Once the server has saved a to-do, its reminder is removed from Reminders, including any that were in those lists before you turned this on. In a shared list it goes for everyone. Some stay longer:

- One with a date or alert stays until that has passed, because the app has no alert of its own for to-dos.
- One that repeats, or alerts at a place, always stays. It is imported once.
- If anything could not be imported, nothing is removed, and the next refresh tries again.

Other lists are never touched.

## Project layout

```
Package.swift, xtool.yml, Support/*.plist     app + widget extension (xtool)
Packages/TrackerCore/                          all the logic — pure Swift, tests run on Linux
  Models, DayPlan, ScheduleMath, PlanOp        reading a day, and the changes chat can propose
  PlanChatHistory                              the Plan chat kept on the phone
  APIClient                                    server client; the server applies every change
  NotificationPlanner, RestState,
  WidgetSchedule                               what to notify / show, as plain testable data
  SleepPlan                                    wake-up time, bedtime and which alarms to set
Sources/Tracker/                               SwiftUI app (AppModel, Services, Views)
Sources/TrackerWidget/                         Lock Screen widget and Live Activity / Dynamic Island UI
docs/                                          BACKEND_AGENT_README.md (the server API)
```

## Tests (all on Linux)

```
cd Packages/TrackerCore && swift test       # unit tests (real server responses are fixtures)
scripts/contract-test.sh                     # + tests against your REAL backend on a temp database
```
Needs Swift 6.1 (`swift.org`) and, for the contract tests, Node and the backend repo at `../personal-tracker` (or `TRACKER_DIR=…`).

The contract tests drive the real server through the same code the app uses: add/split/move/delete blocks, ticks, gym validation, to-dos, weight, stats and wrong key.

## Safety

Nothing changes on the server until you tap **Apply** in Plan chat. Manual edits are the same operations. Block deletes can't touch the Sleep blocks.

The Plan chat stays on the phone (the newest 200 messages, without photos) until you tap the bin or sign out. You can leave the app while Claude is answering: the server finishes, and the app fetches the answer when you come back. A message that got no answer has **Copy** and **Retry**; hold any other message to copy it. The **+** button adds a photo or dictates; the title at the top picks the day. Changes you hadn't applied when the app closed can't be applied later, because the day may have changed: ask again.

You sign in with Firebase (email and password). The password goes to Firebase only; the server then gives this phone its own key, which is kept in the Keychain, never copied to another phone and never written to local preferences. **More → Devices** lists signed-in phones, revokes them, and makes keys for Siri and Google Home that can only add to-dos.
