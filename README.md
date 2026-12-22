# Tracker

Native Flutter app for the [personal tracker](https://tracker.puneet.org.uk/): your day's schedule, gym logging, stats, activity log, a to-do list, and a chat that turns messages into to-dos.

| Tab | What it does |
|---|---|
| **Today** | Week strip, the day's timeline with ticks, water, supplements, gym sets (reps ≤ 99, weight ≤ 99.99, rest timer, PR flags), cardio, notes, daily weigh-in |
| **Stats** | Workouts, streak, PRs, volume, consistency, hydration, weight trend (7d–all) |
| **Chat** | "Call plumber Friday, renew insurance" → to-dos (needs `ANTHROPIC_API_KEY` on the server) |
| **To-do** | Due dates, priority, edit, done view, overdue highlight |
| **More** | Activity log (with *copy all* for the weekly Claude review) and Settings |

It talks to the tracker server's `/api` with a bearer key. The server is the `personal-tracker` repo; nothing is stored in the app except the URL and key.

## Backend setup
In the tracker's `.env` on the Pi, then `tracker-update`:

```
TODO_API_KEY=<openssl rand -hex 24>
ANTHROPIC_API_KEY=<optional, enables Chat>
```

Open the app → **More → Settings**, enter the URL and that key.

## Testing (all free, on Linux)
```
scripts/check.sh        # analyze, 80+ unit/widget tests, web build
scripts/check.sh e2e    # + browser test: real backend on a temp DB, Chromium, screenshots in e2e/out/
```
The browser test needs Chromium (`npx playwright-core install chromium`) and the backend repo at `../personal-tracker` (or `TRACKER_DIR=…`). iOS-only problems (Xcode, CocoaPods, signing) can't be caught here.

## Install on iPhone from Linux (free Apple ID)
1. Push, then GitHub → Actions → **ios-ipa** → Run workflow (manual only; macOS minutes are billed).
2. Download the `PersonalTracker-ipa` artifact and unzip it.
3. `xtool install PersonalTracker.ipa` — free Apple ID apps expire after 7 days; re-run to refresh.

`codemagic.yaml` is an alternative with the same build on Codemagic's free tier.

## Siri / Google Home
Both just call the API:

```
POST https://tracker.puneet.org.uk/api/todos
Authorization: Bearer <TODO_API_KEY>
Content-Type: application/json

{"title": "<spoken text>", "source": "siri"}
```

- **Siri:** a Shortcut with "Dictate Text" → "Get Contents of URL" (POST, JSON body, the header above). Name it "Add to my list".
- **Google Home:** an Assistant routine / IFTTT webhook sending the same request with `"source": "google"`.
