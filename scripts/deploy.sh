#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="$HOME/CarDealerManagementSystem"
TARGET_SHA="${1:?Kullanım: deploy.sh <commit-sha>}"
HEALTH_URL="${HEALTH_URL:-http://localhost:8080/}"
TIMEOUT="${TIMEOUT:-150}"

cd "$APP_DIR"
PREV_SHA="$(git rev-parse HEAD)"

healthy() {
  local code
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$HEALTH_URL" || true)"
  [[ "$code" =~ ^[234] ]]
}

wait_healthy() {
  local waited=0
  while (( waited < TIMEOUT )); do
    if healthy; then return 0; fi
    sleep 5; waited=$(( waited + 5 ))
  done
  return 1
}

deploy() {
  git fetch --prune origin
  git reset --hard "$1"
  docker compose up -d --build
}

echo ">> Deploy: $PREV_SHA -> $TARGET_SHA"
if deploy "$TARGET_SHA" && wait_healthy; then
  echo ">> Başarılı"
  docker image prune -f >/dev/null
  exit 0
fi

echo "!! Sağlık kontrolü başarısız, geri dönülüyor: $PREV_SHA"
docker compose logs --tail=50 app || true
deploy "$PREV_SHA"
wait_healthy && echo ">> Geri dönüş başarılı" || echo "!! Geri dönüşten sonra da sağlıksız"
exit 1