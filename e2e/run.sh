#!/usr/bin/env bash
# End-to-end test: the Flutter web build against the real tracker backend, driven by Chromium.
# Free and Linux-only; catches most problems before you spend macOS minutes on an iOS build.
#
#   e2e/run.sh                      # backend repo expected at ../personal-tracker
#   TRACKER_DIR=/path e2e/run.sh
#
# Needs: flutter, node 20+, python3, and a Chromium (npx playwright-core install chromium).
# Screenshots land in e2e/out/.
set -euo pipefail
cd "$(dirname "$0")/.."
APP_DIR=$PWD
TRACKER_DIR=$(cd "${TRACKER_DIR:-../personal-tracker}" && pwd)
API_PORT=${E2E_API_PORT:-3777}; WEB_PORT=${E2E_WEB_PORT:-8099}; KEY=${E2E_KEY:-e2e-key}
WORK=$(mktemp -d)
cleanup() {
  kill $(jobs -p) 2>/dev/null || true
  [ -f "$WORK/backend.pid" ] && kill "$(cat "$WORK/backend.pid")" 2>/dev/null || true  # the test may have restarted it
  rm -rf "$WORK"
}
trap cleanup EXIT

# 1. throwaway database (schema.prisma pins its path, so push a copy that points at the temp file)
sed "s#file:./dev.db#file:$WORK/e2e.db#" "$TRACKER_DIR/prisma/schema.prisma" > "$WORK/schema.prisma"
(cd "$TRACKER_DIR" && npx prisma db push --skip-generate --schema "$WORK/schema.prisma" >/dev/null)

# 2. backend (and a script the test can use to restart it)
cat > "$WORK/backend.sh" <<EOF
#!/usr/bin/env bash
cd "$TRACKER_DIR"
echo \$\$ > "$WORK/backend.pid"
exec env PORT=$API_PORT JWT_SECRET=s APP_PASSWORD=p TODO_API_KEY=$KEY NODE_ENV=test TEST_DATABASE_URL="file:$WORK/e2e.db" node server/index.js
EOF
chmod +x "$WORK/backend.sh"; "$WORK/backend.sh" >"$WORK/backend.log" 2>&1 &
for _ in $(seq 50); do curl -s "localhost:$API_PORT/api/auth/check" >/dev/null && break; sleep 0.2; done

# 3. app build pointing at it (the key is baked into this throwaway build only)
flutter build web --release --dart-define=API_URL="http://localhost:$API_PORT" --dart-define=API_KEY="$KEY" >/dev/null
python3 -m http.server "$WEB_PORT" --directory build/web >/dev/null 2>&1 &
sleep 1

# 4. seed two weeks of data, then run the browser test
cd e2e
[ -d node_modules ] || npm install --silent
export E2E_API_PORT=$API_PORT E2E_WEB_PORT=$WEB_PORT E2E_KEY=$KEY E2E_RESTART_BACKEND="$WORK/backend.sh" E2E_OUT="$APP_DIR/e2e/out"
node seed.mjs >/dev/null
node e2e.mjs
