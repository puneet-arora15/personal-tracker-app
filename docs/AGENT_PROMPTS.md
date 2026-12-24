# Two agents, two prompts

Copy each block into a fresh Claude Code session started in the right place. The two jobs are independent: the app works without the backend work (Plan chat just falls back to tasks), and the backend work can be done without a phone.

---

## 1. Backend agent — run in your `personal-tracker` checkout

Needs: the `personal-tracker` repo (private) and a clone of the app repo (public) to read the spec and run the contract tests.

```text
You are working in my personal-tracker repo (Express + Prisma + SQLite, runs on my Raspberry Pi).

Do this job: add the backend features the new iOS app needs, exactly as specified in
docs/BACKEND_AGENT_README.md of the app repo, branch native-ios:

  git clone git@github.com:puneet-arora15/personal-tracker-app.git ../personal-tracker-app
  git -C ../personal-tracker-app checkout native-ios
  # then read ../personal-tracker-app/docs/BACKEND_AGENT_README.md fully before changing anything

Rules:
- Work in priority order (P0 first). Do not break any existing endpoint: the web app and the Flutter app use them.
- The schedule-editing rules must match ../personal-tracker-app/docs/schedule-editor-vectors.json exactly.
  Port the logic to server/lib/schedule-editor.js and add a node:test that runs every vector.
- Write the tests the README lists (npm test must stay green). Mock the Anthropic API with ANTHROPIC_BASE_URL.
- /api/plan/chat must never write to the schedule or todos (propose-only).
- If you have a Swift 6 toolchain, also run: TRACKER_DIR=$PWD ../personal-tracker-app/scripts/contract-test.sh
  and make it pass. If not, say so and skip it.
- Commit in small steps on a new branch (e.g. plan-api). Do NOT push to main and do NOT deploy; tell me what to run on the Pi.
- Never put secrets or my personal routine/health details into anything outside this private repo.

When finished, give me: what you built per README section, test output summary, any deviation from the spec and why,
and the exact commands to deploy on the Pi.
```

---

## 2. Local build agent — run on your Linux machine (with your iPhone nearby)

Needs: a Linux box, USB cable, iPhone with Developer Mode on. **You** must do two things yourself (the agent will stop and ask): download `Xcode.xip` from developer.apple.com, and run `xtool setup` in your own terminal (Apple ID + 2FA).

```text
You are on my Linux machine. Build my iOS app from the native-ios branch with xtool and help me test it on my iPhone.

Clone and read the instructions first:

  git clone git@github.com:puneet-arora15/personal-tracker-app.git
  cd personal-tracker-app && git checkout native-ios
  # read docs/BUILD_AGENT_README.md fully, then follow it step by step

Rules:
- Check the prerequisites in section 0 yourself. If Xcode.xip or `xtool setup` is missing, STOP and tell me exactly what
  to do; never ask me to paste my Apple password or 2FA code into this chat.
- The SwiftUI screens have never been compiled. Fix compile errors in Sources/Tracker and Sources/TrackerWidget only;
  don't change Packages/TrackerCore to make the UI build. Commit each fix separately on native-ios (don't push the
  bundleID change). Never commit an API key, an .ipa, or build output.
- Produce the .ipa with `xtool dev build --ipa`, then install with `xtool install` and walk me through the smoke test in section 7.
- This repo is public: no personal data in commits.

When finished, tell me: the .ipa path, the files you changed and why, whether the widget extension built and whether the
Live Activity appeared in the Dynamic Island, and anything that still needs me.
```
