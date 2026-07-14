#!/usr/bin/env bash
# Smoke: docker compose up без ручной настройки БД + demo login.
# Порты по умолчанию 8080/8088/3000; при занятости монорепо — через GATEWAY_PORT/APP_PORT/NUXT_PORT.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export GATEWAY_PORT="${GATEWAY_PORT:-18080}"
export APP_PORT="${APP_PORT:-18088}"
export NUXT_PORT="${NUXT_PORT:-13000}"
PROJECT="${COMPOSE_PROJECT_NAME:-service-g-standalone-smoke}"
GATEWAY="http://127.0.0.1:${GATEWAY_PORT}"
HOST_HDR=listtodo.localhost
# Origin без порта — совпадает с SANCTUM_STATEFUL_DOMAINS=listtodo.localhost
ORIGIN="http://listtodo.localhost"

echo "=== docker compose up ==="
docker compose -p "$PROJECT" up -d --build

echo "=== wait for app (migrate/seed) ==="
ok=0
for i in $(seq 1 90); do
  if docker compose -p "$PROJECT" ps --status running --services 2>/dev/null | grep -qx app; then
    if docker compose -p "$PROJECT" logs app 2>/dev/null | grep -q "Server running"; then
      ok=1
      echo "app ready after ${i} attempts"
      break
    fi
  fi
  # app мог ещё рестартиться после seed
  sleep 2
done
if [ "$ok" != 1 ]; then
  echo "ERROR: app not ready"
  docker compose -p "$PROJECT" ps -a
  docker compose -p "$PROJECT" logs --tail=80 app
  exit 1
fi

echo "=== wait for gateway ==="
ok=0
for i in $(seq 1 45); do
  code=$(curl -sS -o /dev/null -w "%{http_code}" -H "Host: $HOST_HDR" "$GATEWAY/" || echo 000)
  if echo "$code" | grep -qE '200|301|302|304|307'; then
    ok=1
    echo "gateway ready (http=$code)"
    break
  fi
  sleep 2
done
if [ "$ok" != 1 ]; then
  echo "ERROR: gateway not ready"
  docker compose -p "$PROJECT" ps -a
  docker compose -p "$PROJECT" logs --tail=80 gateway
  exit 1
fi

echo "=== check migrate/seed in app logs ==="
docker compose -p "$PROJECT" logs app 2>&1 | tee /tmp/sg-smoke-app.log | tail -n 50
grep -q "Running migrations" /tmp/sg-smoke-app.log || { echo "ERROR: migrations not run"; exit 1; }
grep -qi "DEMO_SEED\|Seeding database\|DEMO users already" /tmp/sg-smoke-app.log || { echo "ERROR: seed not run"; exit 1; }
grep -q "Call to undefined function" /tmp/sg-smoke-app.log && { echo "ERROR: seed failed (faker missing?)"; exit 1; } || true

echo "=== sanctum csrf + demo login ==="
COOKIE_JAR=/tmp/sg-smoke-cookies.txt
rm -f "$COOKIE_JAR"
curl -sS -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
  -H "Host: $HOST_HDR" \
  -H "Accept: application/json" \
  -H "Origin: $ORIGIN" \
  -H "Referer: $ORIGIN/" \
  "$GATEWAY/sanctum/csrf-cookie" -o /dev/null -w "csrf_http=%{http_code}\n"

XSRF=$(grep -E 'XSRF-TOKEN' "$COOKIE_JAR" | awk '{print $7}' | python3 -c 'import sys,urllib.parse; print(urllib.parse.unquote(sys.stdin.read().strip()))')
if [ -z "$XSRF" ]; then
  echo "ERROR: no XSRF-TOKEN cookie"
  cat "$COOKIE_JAR"
  exit 1
fi

LOGIN_CODE=$(curl -sS -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
  -H "Host: $HOST_HDR" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -H "X-XSRF-TOKEN: $XSRF" \
  -H "Origin: $ORIGIN" \
  -H "Referer: $ORIGIN/" \
  -d '{"email":"admin@example.com","password":"password"}' \
  -o /tmp/sg-smoke-login.json -w "%{http_code}" \
  "$GATEWAY/api/auth/login")
echo "login_http=$LOGIN_CODE"
cat /tmp/sg-smoke-login.json
echo
if [ "$LOGIN_CODE" != "200" ] && [ "$LOGIN_CODE" != "204" ]; then
  echo "ERROR: login failed"
  docker compose -p "$PROJECT" logs --tail=50 app
  exit 1
fi

XSRF=$(grep -E 'XSRF-TOKEN' "$COOKIE_JAR" | awk '{print $7}' | python3 -c 'import sys,urllib.parse; print(urllib.parse.unquote(sys.stdin.read().strip()))')

USER_CODE=$(curl -sS -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
  -H "Host: $HOST_HDR" \
  -H "Accept: application/json" \
  -H "X-XSRF-TOKEN: $XSRF" \
  -H "Origin: $ORIGIN" \
  -H "Referer: $ORIGIN/" \
  -o /tmp/sg-smoke-user.json -w "%{http_code}" \
  "$GATEWAY/api/user")
echo "user_http=$USER_CODE"
cat /tmp/sg-smoke-user.json
echo
grep -q 'admin@example.com' /tmp/sg-smoke-user.json || { echo "ERROR: unexpected /api/user"; exit 1; }

echo "SMOKE_OK"
