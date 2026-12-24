# Build the Tracker iOS app into an .ipa (instructions for a Claude agent)

**You are running on the owner's own Linux machine.** Goal: build `Tracker.ipa` from branch `native-ios` with [xtool](https://xtool.sh), get it onto their iPhone if they want, and fix whatever stops it compiling.

Read this whole file first. Two things need the human (see "Stop and ask"); everything else you do yourself.

## Why you're needed

The app was written on a machine with **no Xcode and no iOS SDK**. The logic package (`Packages/TrackerCore`) is compiled and tested (107 tests). The SwiftUI screens (`Sources/Tracker/Views/*`) and the Live Activity widget (`Sources/TrackerWidget`) were only **syntax-checked**, never type-checked against SwiftUI. **Expect a handful of compile errors on the first build.** Fixing them is the main job.

## 0. Prerequisites — check, don't assume

```bash
swift --version          # need Swift 6.x
xtool --version          # need xtool installed (extension support: current release)
xtool sdk                # should report an installed Darwin/iOS SDK
```

### Stop and ask the human if any of these is missing
1. **xtool not installed** → install per <https://xtool.sh/documentation/xtooldocs/installation-linux>. Follow that page; don't improvise.
2. **No iOS SDK** (`xtool sdk` says none) → the owner must download `Xcode.xip` from developer.apple.com (needs their Apple ID login in a browser; you cannot do this) and then you run `xtool sdk install <path-to-Xcode.xip>`.
3. **Not signed in to Apple** → `xtool auth login` is interactive (Apple ID + 2FA code). Ask the owner to run it in their own terminal. Never ask them to paste their password into this chat.

Do not work around these. Report exactly which one blocks you.

## 1. Get the code

```bash
git clone git@github.com:puneet-arora15/personal-tracker-app.git
cd personal-tracker-app
git checkout native-ios
```
(The repo uses the SHA-256 object format; any recent git handles it. Do not `git init` a copy.)

## 2. Confirm the logic layer is healthy

```bash
cd Packages/TrackerCore && swift test
```
Expected: all tests pass; `ContractTests` are *skipped* (they need a server). If anything fails here, stop and report — this layer must not be changed lightly. (If you must change it, `EXPORT_VECTORS=1 swift test --filter VectorTests` regenerates `docs/schedule-editor-vectors.json`, and `docs/BACKEND_AGENT_README.md` §3 must stay consistent.)

## 3. Make the bundle id unique

Free Apple IDs need a bundle id nobody else has used. In `xtool.yml` change `bundleID: com.puneet.tracker` to something specific to the owner (ask them, or use e.g. `com.<their-handle>.tracker`). Leave `product`, `infoPath` and the `extensions:` block exactly as they are. Don't push this change unless the owner asks.

## 4. Build the .ipa

```bash
cd <repo root>            # where xtool.yml lives
xtool dev build --ipa      # add: --configuration release   for an optimised build
ls xtool/                  # the .ipa / .app land here
```
`xtool dev build --help` shows the exact flags for the installed version; trust it over this file. The `.ipa` from `build` is **not signed for the phone** — signing happens when you install (step 6).

## 5. Fix compile errors (the main task)

Loop: build → read the first error → fix → rebuild, until it builds clean. Rules:

- Edit only `Sources/Tracker/**` and `Sources/TrackerWidget/**` (and `Support/*.plist` / `xtool.yml` if the build says so). `Packages/TrackerCore/**` is tested logic: don't change it to make UI compile; if a UI file needs an API Core doesn't expose, make it `public` there and rerun `swift test`.
- Target is **iOS 17**, Swift language mode 5, **no third-party packages**. Prefer plain, well-known SwiftUI APIs over clever ones; the simplest fix that preserves behaviour wins.
- Likely trouble spots, in rough order: a SwiftUI modifier signature or label (e.g. `Text(timerInterval:…)`, `ProgressView(timerInterval:…)`, `Label` closures, `.presentationDetents`), `@Observable` usage in `AppModel`, `UIKeyboardType`/UIKit imports, `Activity<…>` / `ActivityContent` calls in `Services/LiveActivityService.swift`, `UNUserNotificationCenterDelegate` async method signatures in `Services/NotificationService.swift`, and the widget extension product/Info.plist wiring (`Support/TrackerWidget-Info.plist`, `xtool.yml` `extensions:`).
- If the **extension** can't be made to build with the installed xtool, report it with the exact error. As a fallback you may temporarily comment out the `extensions:` block in `xtool.yml` to confirm the main app builds, but say clearly that Live Activity / Dynamic Island then won't work, and don't commit that.
- Commit each logical fix separately on `native-ios` (`git commit -m "…"`). Don't commit `.ipa`, `xtool/`, `.build/`, or anything containing an API key.

## 6. Install on the iPhone (if the owner wants it)

Prereqs on the phone: Settings → Privacy & Security → **Developer Mode** on; connected by USB (or paired on Wi-Fi).

```bash
xtool devices                     # the phone should be listed
xtool install xtool/Tracker.ipa    # signs with the owner's free Apple ID and installs
```
(or `xtool dev` which builds and installs in one go.) Free Apple ID limits: the app stops launching after **7 days** — re-run to refresh; the widget extension consumes a second App ID.

## 7. Smoke test with the owner

Ask the owner (don't fetch secrets yourself) to open the app and:
1. enter their server URL and API key (it is stored in the iOS Keychain; never write the key to a file or commit);
2. check **Today** shows the day with a "Now" card and a live countdown;
3. tick an item; open a gym block and confirm a set (rest timer should run);
4. **More → Settings →** allow notifications → "Send a test notification";
5. Settings → Dynamic Island → toggle on → "Refresh now": the Live Activity should appear in the Dynamic Island / Lock Screen;
6. **Plan** tab: expect a note that planning chat isn't enabled on the server yet (the backend work is separate — `docs/BACKEND_AGENT_README.md`), and that messages become tasks.

Capture anything odd (screenshots, `xtool` output, Console logs) and report it.

## 8. Report back

Give the owner:
- the path of the built `.ipa` and the xtool version used;
- every file you changed and why (one line each), and the commits you made;
- whether the **widget extension** built and whether the Live Activity actually appeared on the device;
- anything you could not do and why (especially anything that needed the owner);
- remaining warnings/risks.

## Do not

- touch the Raspberry Pi, the backend repo, or `Packages/TrackerCore` logic to make the UI build;
- commit secrets, `.ipa` files, build output, or personal data (this repo is **public**);
- skip tests, loosen assertions, or delete code to make a build pass;
- run `xtool` commands that wipe the owner's Apple developer certificates/devices unless they ask.
