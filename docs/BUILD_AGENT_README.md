# Build the Tracker iOS app into an .ipa (instructions for a Claude agent)

**You are running on the owner's own Linux machine.** Goal: build `Tracker.ipa` from branch `native-ios` with [xtool](https://xtool.sh), get it onto their iPhone if they want, and fix whatever stops it compiling.

Read this whole file first. Two things need the human (the Xcode download and `xtool setup`, see §0); everything else you do yourself.

## Why you're needed

The app was written on a machine with **no Xcode and no iOS SDK**. The logic package (`Packages/TrackerCore`) is compiled and tested (107 tests). The SwiftUI screens (`Sources/Tracker/Views/*`) and the Live Activity widget (`Sources/TrackerWidget`) were only **syntax-checked**, never type-checked against SwiftUI. **Expect a handful of compile errors on the first build.** Fixing them is the main job.

## 0. Set up xtool (one-off) — check each item, do what you can, ask for the rest

Source of truth: <https://xtool.sh/documentation/xtooldocs/installation-linux>. If anything below disagrees with that page, the page wins.

| # | Need | Check | Who |
|---|---|---|---|
| 1 | **Swift toolchain** (the guide currently says **6.4**; this package needs ≥ 6.0) | `swift --version` | you — install from <https://swift.org/install/linux> if missing |
| 2 | **usbmuxd** (talks to the phone) | `usbmuxd --help` | you — `sudo apt-get install usbmuxd` (optional: `libimobiledevice-utils` for `ideviceinfo`) |
| 3 | **xtool** | `xtool --help` | you — see below |
| 4 | **Xcode.xip** (the iOS SDK source; guide says Xcode 27.1) | file exists | **the owner**: must download it in a browser from <https://developer.apple.com/download/all/?q=Xcode> (Apple ID login). You cannot `curl` it |
| 5 | **`xtool setup`** (Apple login + SDK install) | `swift sdk list` shows `darwin` | **the owner**, in their own terminal (interactive) |

Install xtool (item 3):
```bash
curl -fL "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" -o xtool
chmod +x xtool && sudo mv xtool /usr/local/bin/
xtool --help
```

`xtool setup` (item 5) asks two things, so tell the owner what to choose:
- **Login mode:** `1: Password` works with a free Apple ID (it uses private Apple APIs, so a throwaway Apple ID is a sensible precaution); `0: API Key` is only for the paid $99 programme. Then email + password + 2FA code.
- **Path to Xcode.xip:** where they saved it. xtool unpacks it and installs a Swift SDK (several GB, takes a while).

### Stop and ask the owner if any of items 4–5 is missing
You cannot do them: they need the owner's Apple ID, password and 2FA. Never ask the owner to paste a password or 2FA code into this chat; tell them to run `xtool setup` themselves and come back. Report exactly which item blocks you, and do nothing else until it is done. Don't try to work around a missing SDK.

If the installed Swift/xtool is newer than what this repo was tested with (Swift 6.1.2 on Linux for `TrackerCore`), step 2 below tells you what to do if tests fail.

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

## Known xtool issue — do not remove this workaround

xtool (≤ 2.0.0-beta.5 at the time of writing) links every app extension with `-e _NSExtensionMain`, so nothing references the widget's `@main` and the linker **strips all of it**: the `.appex` builds, signs and installs fine but is ~49 KB and empty, so the Dynamic Island shows a blank pill. Upstream: <https://github.com/xtool-org/xtool/issues/313> (open).

`Package.swift` works around it with `linkerSettings: [.unsafeFlags(["-Xlinker", "-u", "-Xlinker", "_main"])]` on the `TrackerWidget` target. Keep xtool's entry point and *add* this flag: replacing the entry point instead reportedly crashes in Apple's ExtensionFoundation on iOS 27.

Check after any build/xtool upgrade: **Settings → Dynamic Island → Diagnose Live Activity** prints `executable size`; under ~150 KB it flags `EMPTY`. If upstream fixes #313 you may remove the flag, but re-test the island on a real phone first.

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
5. Settings → Dynamic Island → toggle on → "Test: 20 s rest timer", then lock the phone: the countdown should appear in the Dynamic Island / Lock Screen;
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
