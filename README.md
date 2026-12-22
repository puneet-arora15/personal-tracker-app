# Personal Tracker app

Flutter wrapper for the [personal tracker](https://tracker.puneet.org.uk/) with a chat-to-to-do tab and a native to-do list.

Tabs: **Tracker** (the website in a WebView) · **Chat** (message → to-dos via Claude) · **To-do** · **Settings** (URL + API key).

## Backend
The to-do API lives in the `personal-tracker` server (`/api/todos`, `/api/chat`). Set these in its `.env` on the Pi, then run `tracker-update`:

```
TODO_API_KEY=<openssl rand -hex 24>
ANTHROPIC_API_KEY=<optional, enables Chat>
```

## Install on iPhone from Linux (free Apple ID)
1. Push this repo. On GitHub: Actions → **ios-ipa** → Run workflow (manual only, macOS minutes are billed).
2. Download the `PersonalTracker-ipa` artifact and unzip it.
3. `xtool install PersonalTracker.ipa` (free Apple ID: re-install every 7 days).

`codemagic.yaml` is an alternative with the same build on Codemagic's free tier.

## Siri / Google Home
Both just call the API:

```
POST https://tracker.puneet.org.uk/api/todos
Authorization: Bearer <TODO_API_KEY>
Content-Type: application/json

{"title": "<spoken text>", "source": "siri"}
```

- **Siri:** a Shortcut with "Ask for Input" (or Dictate Text) → "Get Contents of URL" (POST, JSON, the header above). Name it "Add to my list".
- **Google Home:** an Assistant routine / IFTTT webhook that sends the same request with `"source": "google"`.

## Development
```
scripts/check.sh
```
