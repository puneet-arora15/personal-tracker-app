# CLAUDE.md — Tracker (native iOS)

Native SwiftUI rewrite of the tracker app. Server = the `personal-tracker` repo (Express/Prisma/SQLite). The old Flutter app is on `main`; this is branch `native-ios`.

## Where things go
- **All logic goes in `Packages/TrackerCore`** (no UIKit/SwiftUI). It must build and test on Linux: `cd Packages/TrackerCore && swift test`. Add a test for every rule.
- `Sources/Tracker` is SwiftUI + Apple frameworks only (views, `AppModel`, `Services/`). Keep it thin: decisions belong in Core.
- `Sources/TrackerWidget` holds two things. The Live Activity only ever shows the gym rest timer (`RestState` / `TrackerActivityAttributes` from Core). The Lock Screen widget (`NowNextWidget`) shows the current and next block.
- Schedule blocks, including work and sleep, are notifications until the Lock Screen widget works; then only sleep is (`NotificationPlanner`, `widgetShowsBlocks`).

## Rules worth remembering
- Swift language mode 5, iOS 17 minimum. No third-party packages.
- A day's blocks end at `endTime`, else the end parsed from `label`, else the next block's start (capped). Gaps are legal. Deleting leaves free time. See `ScheduleMath`. The closing Sleep block starts at `24:00` and is not flagged `isBookend` — use `isScheduled` / `isMidnightClose`.
- The server makes every schedule change (`POST /api/plan/apply`); the rules and their test cases live in `personal-tracker` (`server/lib/schedule-editor.js`, `server/fixtures/schedule-editor-vectors.json`). Never resend an apply that got no answer: it may have been saved.
- Times are wall-clock via `DateKey.instant` (never add minutes to midnight: DST).
- The wake-up alarm (`WakeAlarmService`, AlarmKit) has no snooze on purpose: a snooze is a countdown Live Activity and needs widget code. `WakeAlarmPlanner` keeps existing alarms when a day could not be loaded; never cancel before adding.
- Reps are whole 0–99, weight ≤ 99.99 (`InputRules`); the server rejects more.
- Sign-in: `SignIn.swift` calls Firebase's REST API (no SDK), then `POST /api/session` swaps the ID token for this phone's own `trk_` key. A 401 signs the app out. There is no pasted-key option, and the server address is fixed in `AppModel.server`. Never store the phone key outside the Keychain.
- Apple Health is read-only and copied to the server while the app is open (`HealthSync`, `HealthService`). The planning chat must not get it unless the owner asks. Entitlements live in `Support/Tracker.entitlements`; `healthkit` works with a free Apple ID, `healthkit.background-delivery` does not get through xtool on one.
- The app shares the schedule with the widget through an App Group, or a team-wide Keychain group when the signer left App Groups out (`WidgetStore.shared`). Signing tools rename groups, so names come from the signing profile, never from `Support/*.entitlements`. A free Apple ID allows one group per app.

## xtool workaround (do not remove)
`Package.swift` adds `-u _main` to the `TrackerWidget` linker settings because xtool's `-e _NSExtensionMain` otherwise lets the linker strip the whole widget (xtool-org/xtool#313) → blank Dynamic Island. Diagnose Live Activity reports the extension's binary size to catch a regression.

## Verifying changes (no Xcode here)
1. `cd Packages/TrackerCore && swift test`
2. `scripts/contract-test.sh` — runs against the real backend on a temp DB
3. UI/service files: `swiftc -parse` for syntax; `AppModel` + `Services` can be type-checked against stub Apple frameworks (see git history of this file for how). SwiftUI views cannot be type-checked off-Apple — keep them simple and use only well-known APIs.

## Backend
Everything the app needs from the server beyond today's API is specified in `docs/BACKEND_AGENT_README.md`.
