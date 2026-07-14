#!/usr/bin/env bash
# Напоминание: обратный sync выполняется в монорепо, не здесь.
# Полная инструкция: scripts/sync-to-parent.md

set -euo pipefail

cat <<'EOF'
Обратный sync (standalone → exampleProjectSail) запускается В МОНОРЕПО:

  cd /path/to/exampleProjectSail
  git remote add service-g-standalone https://github.com/dvtikhonov/service-g-standalone.git   # один раз
  git fetch service-g-standalone
  git subtree pull -P service-g service-g-standalone main -m "Sync service-g from service-g-standalone"

После pull вручную разрешите конфликты:
  - оставьте монорепо-Dockerfile (пути service-g/...)
  - не заменяйте стек монорепо на внутренний mysql из standalone

Подробнее: scripts/sync-to-parent.md
EOF
