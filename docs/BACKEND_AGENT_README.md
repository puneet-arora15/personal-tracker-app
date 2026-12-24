# Backend work for the Tracker iOS app

**Audience:** a Claude agent working in the `personal-tracker` repo (Express + Prisma + SQLite, runs on a Raspberry Pi behind a Cloudflare tunnel).
**Goal:** add the endpoints the native iOS app needs so that you can say, in chat, *"move the gym to 6pm tomorrow and add a 30 min call at 3"* and the schedule changes.

The iOS app lives in `personal-tracker-app` (branch `native-ios`). It already works against today's server; everything below is additive. The app detects what the server supports from `GET /api/capabilities` and falls back gracefully, so you can ship the items in order.

> **Rule zero: do not break the existing API.** The web app, the old Flutter app (`main` of `personal-tracker-app`) and the iOS app all use it. Only add; where this document says "change", the change must be backwards compatible.

## How to check your work

1. `npm test` in `personal-tracker` — must stay green; add the tests listed in §7.
2. From the app repo: `scripts/contract-test.sh` (set `TRACKER_DIR=/path/to/personal-tracker`). It boots *your* backend on a temp DB and runs the Swift client against it (10 contract tests today). It must stay green, and `testPlanEndpointsAreEitherBuiltOrReportedAsNotSupported` will start exercising `/api/plan/chat` once you build it.
3. `docs/schedule-editor-vectors.json` (in the app repo) is ground truth for the schedule-editing rules in §3. Your implementation must reproduce every case. See §7.

## Priorities

| P | Item | Section |
|---|---|---|
| **P0** | `GET /api/capabilities` | §1 |
| **P0** | Schedule model: server-computed labels/positions, `endTime`, field whitelist | §2 |
| **P0** | Op semantics + `POST /api/plan/apply` | §3, §4 |
| **P0** | `POST /api/plan/chat` (Claude agent, propose-only) | §5 |
| P1 | Todos: `dueTime` | §6 |
| P2 | APNs push for Live Activities (needs the paid $99 Apple account) | §8 |
| P2 | Weekly review export | §9 |

---

## 0. What exists today (do not regress)

Auth: every `/api` data route needs `Authorization: Bearer <key>` with a phone's key from signing in (`requireKey`). Keep using it on new routes.

Routes the apps use: `/schedule` (GET/POST/PUT/DELETE, `PATCH /reorder`, `POST /regenerate`), `/checks`, `/gym` (+ `/plans`, `/set`, `/set-done`, `/cardio`, `/cardio-done`, `/note`), `/weight`, `/week-config`, `/log`, `/stats`, `/todos`, `/chat`.

A schedule block as returned by `GET /api/schedule?date=YYYY-MM-DD` (`toClientFormat` in `server/routes/schedule.js`):

```json
{ "id": 188, "time": "7:35", "label": "7:35–8:35 AM", "title": "Sauna + Steam", "emoji": "🧖", "note": "…",
  "isGym": false, "gymKey": "", "isBookend": false, "isBlock": false,
  "items": [{"id":"sauna1","label":"Get ready — 10 mins","type":"task"}, {"id":"w_sauna","label":"💧 300ml — rehydrate","macro":"300ml","type":"water"}],
  "tags": [] }
```

Facts about real data that the rules below depend on (verified against a live day):

- `time` is **not zero-padded** (`"6:30"`) and may be `"24:00"`. Parse `H:MM`/`HH:MM`.
- The day starts with a **Sleep bookend** at `00:00` (`isBookend: true`, label `11:30 PM–6:30 AM`) and ends with a **closing Sleep block at `24:00`** (`isBookend: false`, same label, one item "In bed by 11:30 PM"). Both are protected (§3).
- Blocks are **not contiguous**. Breakfast is labelled `8:50–9:50 AM` and Work starts at `10:00`: there is a real 10-minute gap. **The label is where the end time is stored today.**
- Display order is by `position` (the web app and the template use multiples of 10), **not** by `startTime`. `GET /api/schedule` does not return `position`.

---

## 1. `GET /api/capabilities`

```json
{ "version": 1, "features": ["plan-chat", "plan-apply", "block-end-times"] }
```

The app reads these strings (exact): `plan-chat`, `plan-apply`, `block-end-times`. Only list a feature when it is fully working. A 404 means "none", so the app keeps using the old paths. (Optional later: `todo-due-time`, `push-activity`.)

---

## 2. Schedule model changes (P0)

### 2.1 Whitelist writes — fixes a latent 500

`PUT /api/schedule/:id` currently does `prisma.scheduleBlock.update({ data: req.body })`. Any unknown key (e.g. `endTime`, `time`) makes Prisma throw → HTTP 500. Replace with a whitelist of known columns and ignore anything else. Accept `time` as an alias for `startTime`. Do the same for `POST /api/schedule`.

### 2.2 `endTime`

Add `endTime String?` (`"HH:MM"`, nullable) to `ScheduleBlock` (`prisma db push` applies it on the Pi) and include `endTime` in `toClientFormat` **only when non-null**. Accept it on POST/PUT. Then add `block-end-times` to capabilities. The app starts sending `endTime` once it sees that feature; until then it writes the end into `label` only.

### 2.3 Server-side labels and positions

Today the client must write `label` and `position`. Move that to the server so every client (and the chat agent) gets it right:

- **Position:** after any create/update/delete on a day, renumber `position = (index + 1) * 10` for that date's blocks sorted by start time (stable for equal starts). Keep `PATCH /reorder` working as is.
- **Label:** if a write does not include `label`, compute it (§3.2). If it does include one, store it as given (old clients).

### 2.4 Regenerate

`POST /api/schedule/regenerate {date}` is unchanged (wipes and rebuilds from the template, ticks are kept because they are keyed by item id).

---

## 3. Schedule editing semantics (P0) — must match the app exactly

The Swift reference implementation is `Packages/TrackerCore/Sources/TrackerCore/ScheduleEditor.swift` (+ `ScheduleMath.swift`, `TimeOfDay.swift`). The app applies the same logic locally when the server lacks `/plan/apply`, so **server and app must produce identical results**. `docs/schedule-editor-vectors.json` encodes 13 cases (8 successes, 5 errors); port the logic to `server/lib/schedule-editor.js` and make a `node:test` that runs every vector.

### 3.1 Model

- A day is a list of blocks sorted by start time. The **end** of block *i* is, in order of preference:
  1. its own `endTime`, if valid and `> start`;
  2. the end parsed from its `label` (`"8:50–9:50 AM"` → 9:50), if the label is parseable, its parsed start equals the block's start, the end is `> start`, and the block is not a bookend;
  3. the next block's start (or `24:00` for the last block);

  and is **never later than the next block's start**.
- Gaps between blocks are legal and meaningful (free time).
- "Real" (live) blocks: not `isBookend` and start `< 24:00`. Only real blocks can be "now", get notifications, or be relabelled.
- **Protected:** any block that is not real (both Sleep blocks) cannot be deleted. Their labels are never rewritten.

### 3.2 Label format

`label(start, end)`: 12-hour clock, no leading zero on hours, minutes always two digits.
If start and end are in the same meridiem, show it once at the end: `6:30–6:50 AM`, `12:00–1:00 PM`, `1:00–6:00 PM`.
Otherwise on both: `10:00 AM–12:00 PM`, `11:00 PM–12:00 AM`. `24:00` prints as `12:00 AM`. The separator is an en dash `–` (U+2013).
Verified: this reproduces every label in a real server-generated day.

### 3.3 Operations

All block ops carry `date`. Every op is applied independently (a failing op does not stop later ones). Block ids are the numeric ids from `GET /api/schedule`.

**`add_block`** `{date, time, endTime?, title, emoji?, note?, items?, resume?}`
- `time`, `title` required; `time` must not equal the start of another real block (`"<title> already starts at that time"`).
- `endTime`, if given, must be `> time`.
- New block's end: `endTime` if given, else next block's start. Write its label accordingly.
- **Resume rule:** if `endTime` is given and `resume != false` and there is a *host* block — real, not `isGym`, with `host.start < time` and `host.end > endTime` — and no block already starts at `endTime`, also create a continuation block: `time = endTime`, `title = host.title + " (cont.)"`, same emoji, no items, no note. (This is how "a 30 min call at 3pm during Work" leaves Work running afterwards.)
- Items with empty `id` get a generated unique id (`"x"` + 8 hex chars).
- Relabel the host (its end is now the new block's start).

**`update_block`** `{date, blockId, time?, endTime?, title?, emoji?, note?, items?}`
- Only the given fields change. `endTime: ""` clears an explicit end.
- If `time` changes (and no `endTime` is given) the block **keeps its length**: new end = new start + old effective length (capped at 24:00). It must not collide with another real block's start.
- Re-sort; recompute ends.

**`delete_block`** `{date, blockId}` — removes the block. **Neighbours are not stretched** (free time is left behind). Protected blocks → error.

**`regenerate_day`** `{date}` — as §2.4.

**Relabel rule (all ops):** after applying the op and re-sorting, rewrite a real block's label iff the block was touched by the op, **or** its start changed, **or** its effective end changed (e.g. it was cut short by a block that now starts earlier). Untouched blocks keep their stored label byte-for-byte. Then renumber positions.

**Error messages (exact text — the app shows them):**

| Case | Message |
|---|---|
| missing field | `Missing time` / `Missing title` / `Missing date` |
| bad time | `“25:00” is not a valid time` (curly quotes) |
| start taken | `Lunch already starts at that time` |
| end ≤ start | `A block must end after it starts` |
| unknown id | `Block 999999 was not found on that day` |
| protected | `Sleep can't be removed` |

To-do ops: `add_todo {title, due?, dueTime?, priority?}`, `update_todo {todoId, title?, due?, dueTime?, priority?, done?}` (`due: ""` clears), `complete_todo {todoId}`, `delete_todo {todoId}` — thin wrappers over the existing todo routes.

Gym plan ops (capability `gym-ops`): `add_exercise {gymKey, title, sets, reps, weight?, unit?}`, `update_exercise {gymKey, exerciseId, title?, sets?, reps?, weight?}`, `remove_exercise {gymKey, exerciseId}`. They change the plan itself, not one day, so they carry no `date`; `title` is the exercise name. The app lists the op groups it can read in the chat request (`"supports": ["gym-ops"]`), and the server must not propose gym ops without it: an app that doesn't know an op rejects the whole reply.

Repeating week ops (capability `week-ops`, and `"week-ops"` in `supports`): `add_weekly_block {days, time, endTime?, title, emoji?, note?}`, `update_weekly_block {days, blockKey, time?, endTime?, title?, emoji?, note?, gymKey?}`, `remove_weekly_block {days, blockKey}`, `reset_weekly_days {days}`. `days` is a list of `"mon"`…`"sun"`; `blockKey` names a block of the week (`gym`, `lunch`, `work-pm`, …) and comes from the server. They apply from today on, including to coming days that are already saved. A result can carry a `note` naming saved days that were left unchanged.

---

## 4. `POST /api/plan/apply` (P0)

Request:
```json
{ "proposalId": "p_123", "ops": [ {"op":"add_block","date":"2026-12-25","time":"15:00","endTime":"15:30","title":"Call plumber","emoji":"📞"} ] }
```
Response (always HTTP 200 for well-formed requests, even if some ops fail):
```json
{ "results": [ {"index": 0, "ok": true}, {"index": 1, "ok": false, "error": "Lunch already starts at that time"} ],
  "undo": [ {"op":"delete_block","date":"2026-12-25","blockId":412} ] }
```
- Apply ops in order, each in its own DB transaction.
- `undo` (optional but wanted): the inverse ops for everything that succeeded, in reverse order (e.g. an `update_block` restoring the old `time`/`title`, a `delete_block` for a created block, an `add_block` recreating a deleted one). The app will offer "Undo" when present.
- 400 only for a malformed body (`ops` not an array, more than 30 ops, unknown `op`).

---

## 5. `POST /api/plan/chat` (P0) — the Claude agent

**Propose-only: this endpoint never writes to the schedule or todos.** The app shows the ops as a checklist and calls `/api/plan/apply` when the user taps Apply.

Request:
```json
{ "message": "move the gym to 6pm tomorrow and add a 30 min call at 3",
  "date": "2026-12-25", "today": "2026-12-24", "timezone": "Europe/London",
  "history": [ {"role":"user","text":"…"}, {"role":"assistant","text":"…"} ] }
```
`date` is the day the user is looking at ("planning Tomorrow"). Resolve relative dates ("Friday") against `today` in `timezone`.

Response:
```json
{ "reply": "Moved the gym to 6pm and added a call at 3. Work will resume at 3:30.",
  "proposalId": "p_8f2c",
  "ops": [ {"op":"update_block","date":"2026-12-25","blockId":188,"time":"18:00","summary":"Move GYM — Upper Pull from 6:50 AM to 6:00 PM"},
           {"op":"add_block","date":"2026-12-25","time":"15:00","endTime":"15:30","title":"Call","emoji":"📞","summary":"Add Call 3:00–3:30 PM"} ] }
```
`summary` is a short human sentence per op (the app shows it; if absent it builds one). `ops: []` is valid ("nothing to change", or a question back to the user in `reply`).

### Implementation

- Use the Claude API (`ANTHROPIC_API_KEY`, already used by `/api/chat`). Model from env `PLAN_MODEL`, default `claude-haiku-5-5`. Make the base URL overridable with `ANTHROPIC_BASE_URL` so tests can point it at a mock server.
- **Tool use, two phases.**
  - *Read tools* (no side effects): `get_schedule(date)` → the day's blocks incl. ids; `list_todos(status)`; `get_week_config(weekStart)`. Let the model call them as needed (cap at ~6 calls).
  - *Final tool* `propose_changes({reply, ops})` — force it for the last turn (`tool_choice`), so output is structured, never free text parsed with regex.
- **Validate before returning.** Run the ops through the §3 editor in dry-run on the real day(s) (sequentially, each op against the state left by the previous). If any op fails, send the error text back to the model as a tool result and let it correct (max 2 retries); never return an op that would fail. Drop `summary`-less ops by generating a summary yourself.
- **System prompt must say:** block ids may only come from `get_schedule`; every block op needs `date`; use `resume` semantics (don't hand-create continuation blocks unless asked); never touch Sleep; gaps are fine; keep ops minimal (≤ 30); prefer moving/adding over regenerating; ask a clarifying question (empty `ops`) when the request is ambiguous; user context — this is a personal gym/health/productivity tracker. The user's routine, health constraints and preferences are in the **private** `personal-tracker/CLAUDE.md`: load that file as context for the planning model at runtime. Do not copy any of it into this (public) repo or into test fixtures.
- **Cost and abuse controls:** `max_tokens` ≈ 1500; cap history at 8 turns; simple per-key rate limit (e.g. 30 requests/hour) → HTTP 429 `{error}`; log token usage.
- No `ANTHROPIC_API_KEY` → 503 `{"error":"ANTHROPIC_API_KEY not set"}` (same as `/api/chat`). Do **not** advertise `plan-chat` in capabilities in that case.
- Unknown route behaviour must stay an HTML/JSON **404 without an `error` field** until built — the app uses that to detect "not supported yet".

---

## 6. Todos: `dueTime` (P1)

Add `dueTime String?` (`"HH:MM"`) to `Todo`; accept on POST/PATCH (`""` clears), return in GET. Optional query `GET /api/todos?due=YYYY-MM-DD`. The app already sends/reads `dueTime` when present. Add `todo-due-time` to capabilities.

---

### Sections

Built, listed as `todo-sections` in capabilities. `GET/POST /api/todo-sections` (`{name}`, at most 40 characters, unique ignoring case), `PATCH/DELETE /api/todo-sections/:id`, `PUT /api/todo-sections/order` `{ids}` (every section). `sectionId` on POST/PATCH `/api/todos` and on `add_todo`/`update_todo`; `0` or `null` means no section. Deleting a section keeps its to-dos. `/plan/chat` offers `sectionId` only when the app sends `todo-sections` in `supports`.

---

## 7. Tests to add

In `server/api.test.js` (existing harness boots the server on a temp DB with `TEST_DATABASE_URL`; keep using it):

- `capabilities` lists exactly the built features.
- **Editor vectors:** load `docs/schedule-editor-vectors.json` (copy it into `server/fixtures/`). For each case: create a day from `inputBlocks` (ids as given), apply `case.op` via `/api/plan/apply`, then `GET /api/schedule` and compare `time`, `label`, `title` and **order** to `expect.blocks`; for error cases assert `results[0].ok === false` and the exact `error`, and that the day is unchanged.
- `plan/apply`: multi-op request with one failing op; returns per-op results; `undo` restores the day when applied.
- `plan/chat` with a **mock Anthropic server** (`ANTHROPIC_BASE_URL`): (a) model returns valid ops → returned; (b) model returns an op that fails validation → error fed back → corrected ops returned; (c) never writes (day unchanged after the call); (d) 503 without key; (e) 429 after the rate limit.
- `PUT /api/schedule/:id` with an unknown field no longer 500s.
- Positions are renumbered and equal time order after every mutation.

Format of the vectors file:
```jsonc
{ "inputBlocks": [ /* server-format blocks, ids 100..113, a real Thursday template */ ],
  "cases": [ { "name": "…", "note": "…", "date": "2026-12-25", "op": { /* a PlanOp */ },
               "expect": { "ok": true, "blocks": [ {"time":"15:00","label":"3:00–3:30 PM","title":"Call plumber"} /* ids 1xx for existing blocks */ ] }
                      // or { "ok": false, "error": "Lunch already starts at that time" } } ] }
```
`expect.blocks` is the whole day in final order. Blocks created by the op have no `id`.

If you change §3 rules deliberately, regenerate the vectors in the app repo (`EXPORT_VECTORS=1 swift test --filter VectorTests` from `Packages/TrackerCore`) and update the Swift editor too — the two must stay identical.

---

## 8. (P2) APNs push so the Dynamic Island advances while the app is closed

**Only do this if the owner has a paid Apple Developer account** — APNs does not work with a free Apple ID. Without it the app already works: it starts the Live Activity when opened and updates it whenever the app runs (opening, ticking, gym rest timer, notification buttons); a Live Activity that is not refreshed goes stale at its block's end and shows "Open Tracker to refresh".

If/when enabled:
- `Device` table: `{id, token, activityPushToStartToken?, createdAt}`; `POST /api/devices` registers. The app will send the device token, the push-to-start token (iOS 17.2+) and per-activity update tokens.
- A worker (setInterval or cron) computes block transitions from the schedule (end-of-block rules in §3.1) and sends APNs `liveactivity` pushes (`apns-push-type: liveactivity`, topic `<bundleId>.push-type.liveactivity`) with the `ContentState` JSON (`title, emoji, start, end, upcoming, nextTitle, nextEmoji, nextStart, done, total, waterMl, restEnd?, restLabel?` — exactly the fields of `LiveActivityState` in `Packages/TrackerCore/Sources/TrackerCore/LiveActivityState.swift`). The system decodes the payload with Swift's default `JSONDecoder`, so `Date` fields must be numbers of **seconds since 2001-01-01 UTC**, not ISO strings. (Written from documentation, not verified on a device — test with a real push before relying on it.)
- Env: `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_KEY_PATH`, `APNS_BUNDLE_ID`. Add `push-activity` to capabilities only when configured.

## 9. (P2) `GET /api/export?weekStart=YYYY-MM-DD`

One JSON document for the weekly Claude review: per day the schedule, ticks, gym sets, weight, plus that week's todos and the activity log. The app's "copy all" currently copies only the log.

---

## Deployment on the Pi

`git pull && npm install && tracker-update` (it runs `prisma db push`, so the new columns appear). New `.env` keys: `PLAN_MODEL` (optional), nothing else beyond `ANTHROPIC_API_KEY`. After deploying, open the app → More → Settings: the "Planning chat / Apply changes / Block end times" rows should show ticks.

## Acceptance checklist

- [ ] `npm test` green, including all 13 editor vectors
- [ ] `scripts/contract-test.sh` green in the app repo (107+ tests)
- [ ] `curl -H "Authorization: Bearer $KEY" $URL/api/capabilities` lists the built features
- [ ] `curl` a plan/chat request → ops validate against `/api/plan/apply`
- [ ] The existing web/Flutter flows still work (no changed response shapes)
- [ ] No endpoint other than `/plan/apply`, `/schedule*`, `/todos*` mutates schedule or todos
