#!/usr/bin/env bash
# Runs the Swift client's tests against the REAL tracker backend on a throwaway database.
# Needs: swift 6, node 20+, and the backend repo at ../personal-tracker (or TRACKER_DIR=…).
set -euo pipefail
cd "$(dirname "$0")/.."
TRACKER_DIR=$(cd "${TRACKER_DIR:-../personal-tracker}" && pwd)
PORT=${PORT:-3790}
FIREBASE_PORT=${FIREBASE_PORT:-3791}   # stand-in for Firebase, see mock-firebase.mjs
APP_DIR=$PWD
WORK=$(mktemp -d)
cleanup() { cat "$WORK"/*pid 2>/dev/null | xargs -r kill 2>/dev/null || true; rm -rf "$WORK"; }
trap cleanup EXIT

# schema.prisma pins the DB path, so push a copy that points at the temp file
sed "s#file:./dev.db#file:$WORK/test.db#" "$TRACKER_DIR/prisma/schema.prisma" > "$WORK/schema.prisma"
(cd "$TRACKER_DIR" && npx prisma db push --skip-generate --schema "$WORK/schema.prisma" >/dev/null)

node scripts/mock-firebase.mjs "$FIREBASE_PORT" "$WORK" >"$WORK/firebase.log" 2>&1 &
echo $! > "$WORK/firebase-pid"

cd "$TRACKER_DIR"
KEY=$(TEST_DATABASE_URL="file:$WORK/test.db" node scripts/devices.js add contract)
PORT=$PORT NODE_ENV=test TEST_DATABASE_URL="file:$WORK/test.db" \
  FIREBASE_PROJECT_ID=contract FIREBASE_API_KEY=contract-web-key FIREBASE_OWNER_UID=owner FIREBASE_CERTS_URL="http://localhost:$FIREBASE_PORT/certs" \
  node server/index.js >"$WORK/server.log" 2>&1 &
echo $! > "$WORK/pid"
cd "$APP_DIR"
ready=""
for _ in $(seq 75); do
  if curl -s "localhost:$PORT/api/health" >/dev/null; then ready=1; break; fi
  sleep 0.2
done
[ -n "$ready" ] || { echo "backend did not start:"; cat "$WORK/server.log"; exit 1; }
ready=""
for _ in $(seq 75); do
  if curl -s "localhost:$FIREBASE_PORT/certs" >/dev/null; then ready=1; break; fi
  sleep 0.2
done
[ -n "$ready" ] || { echo "mock Firebase did not start:"; cat "$WORK/firebase.log"; exit 1; }

cd Packages/TrackerCore
TRACKER_URL="http://localhost:$PORT" TRACKER_KEY=$KEY FIREBASE_URL="http://localhost:$FIREBASE_PORT/v1" swift test "$@"
