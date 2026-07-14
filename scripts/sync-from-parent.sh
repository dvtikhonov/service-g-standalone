#!/usr/bin/env bash
# Подтянуть изменения каталога service-g/ из монорепо exampleProjectSail в этот standalone-репозиторий.
#
# Каноничный поток: разработка здесь (service-g-standalone); периодический sync из родителя
# (точечные правки в монорепо) или наоборот — см. scripts/sync-to-parent.md.
#
# Использование:
#   ./scripts/sync-from-parent.sh [/path/to/exampleProjectSail]
#   PARENT_PATH=../exampleProjectSail ./scripts/sync-from-parent.sh
#   PARENT_URL=https://github.com/<org>/exampleProjectSail.git ./scripts/sync-from-parent.sh
#
# Переменные:
#   PARENT_PATH   — локальный путь к монорепо (по умолчанию: ../exampleProjectSail)
#   PARENT_URL    — URL git remote монорепо (если нет локальной копии)
#   EXPORT_BRANCH — имя временной ветки subtree split (по умолчанию: service-g-export)
#   PREFIX        — префикс в монорепо (по умолчанию: service-g)
#   MERGE         — 1 (по умолчанию) выполнить merge; 0 только fetch в refs/sync/from-parent
#   SKIP_SPLIT    — 1 не делать subtree split (ожидается уже существующая EXPORT_BRANCH у родителя)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PREFIX="${PREFIX:-service-g}"
EXPORT_BRANCH="${EXPORT_BRANCH:-service-g-export}"
MERGE="${MERGE:-1}"
SKIP_SPLIT="${SKIP_SPLIT:-0}"

if [[ -n "${1:-}" ]]; then
  PARENT_PATH="$1"
fi
PARENT_PATH="${PARENT_PATH:-../exampleProjectSail}"
PARENT_URL="${PARENT_URL:-}"

die() {
  echo "error: $*" >&2
  exit 1
}

if [[ -n "$(git status --porcelain)" ]]; then
  die "рабочее дерево не чистое. Закоммитьте или спрячьте изменения перед sync."
fi

TMP_REMOTE="parent-monorepo-sync"
cleanup() {
  git remote remove "$TMP_REMOTE" 2>/dev/null || true
}
trap cleanup EXIT

if [[ -n "$PARENT_URL" ]]; then
  echo "==> Fetch из remote монорепо: $PARENT_URL"
  git remote add "$TMP_REMOTE" "$PARENT_URL" 2>/dev/null \
    || git remote set-url "$TMP_REMOTE" "$PARENT_URL"
  git fetch "$TMP_REMOTE" "+refs/heads/${EXPORT_BRANCH}:refs/remotes/${TMP_REMOTE}/${EXPORT_BRANCH}" \
    || die "ветка ${EXPORT_BRANCH} не найдена на remote. Сначала в монорепо: git subtree split -P ${PREFIX} -b ${EXPORT_BRANCH} && git push <remote> ${EXPORT_BRANCH}"
  FETCH_REF="refs/remotes/${TMP_REMOTE}/${EXPORT_BRANCH}"
elif [[ -d "$PARENT_PATH/.git" ]] || [[ -f "$PARENT_PATH/.git" ]]; then
  PARENT_ABS="$(cd "$PARENT_PATH" && pwd)"
  echo "==> Родительское монорепо: $PARENT_ABS"

  if [[ "$SKIP_SPLIT" != "1" ]]; then
    echo "==> subtree split -P ${PREFIX} -b ${EXPORT_BRANCH}"
    (
      cd "$PARENT_ABS"
      # Обновляем/создаём ветку экспорта (повторный split безопасен).
      git subtree split -P "$PREFIX" -b "$EXPORT_BRANCH"
    )
  else
    echo "==> SKIP_SPLIT=1 — используем существующую ${EXPORT_BRANCH}"
    git -C "$PARENT_ABS" rev-parse --verify "$EXPORT_BRANCH" >/dev/null \
      || die "в родителе нет ветки ${EXPORT_BRANCH}"
  fi

  git remote add "$TMP_REMOTE" "$PARENT_ABS" 2>/dev/null \
    || git remote set-url "$TMP_REMOTE" "$PARENT_ABS"
  git fetch "$TMP_REMOTE" "+refs/heads/${EXPORT_BRANCH}:refs/remotes/${TMP_REMOTE}/${EXPORT_BRANCH}"
  FETCH_REF="refs/remotes/${TMP_REMOTE}/${EXPORT_BRANCH}"
else
  die "укажите существующий PARENT_PATH (сейчас: ${PARENT_PATH}) или PARENT_URL"
fi

git update-ref refs/sync/from-parent "$FETCH_REF"
echo "==> Экспорт сохранён в refs/sync/from-parent ($(git rev-parse --short refs/sync/from-parent))"

echo ""
echo "Внимание: при merge возможны конфликты по Dockerfile / docker-compose.yml / nginx / .env*."
echo "В standalone оставляйте автономные варианты (внутренний MySQL, COPY без префикса service-g/)."
echo "Монорепо-пути в этих файлах после merge отклоняйте."
echo ""

if [[ "$MERGE" != "1" ]]; then
  echo "MERGE=0 — merge пропущен. Дальше вручную:"
  echo "  git merge refs/sync/from-parent -m \"Sync from parent monorepo\""
  exit 0
fi

echo "==> Merge refs/sync/from-parent → $(git branch --show-current)"
git merge refs/sync/from-parent -m "Sync from parent monorepo"

echo ""
echo "Готово. Проверьте конфликты (особенно Dockerfile, docker-compose.yml) и запустите smoke:"
echo "  docker compose up --build"
