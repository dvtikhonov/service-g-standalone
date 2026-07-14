# Синхронизация: standalone → монорепо (push / subtree pull)

Каноничный поток: основная разработка в **service-g-standalone**; в `exampleProjectSail/service-g/` — периодический подтягивание или точечные правки.

Этот репозиторий: https://github.com/dvtikhonov/service-g-standalone

## Обратный sync (команды в монорепо)

Выполнять в корне **exampleProjectSail** (не в этом репозитории).

### Один раз — добавить remote

```bash
git remote add service-g-standalone https://github.com/dvtikhonov/service-g-standalone.git
```

### Подтянуть `main` standalone в `service-g/`

```bash
git fetch service-g-standalone
git subtree pull -P service-g service-g-standalone main -m "Sync service-g from service-g-standalone"
```

Альтернатива без именованного remote (URL напрямую):

```bash
git subtree pull -P service-g https://github.com/dvtikhonov/service-g-standalone.git main \
  -m "Sync service-g from service-g-standalone"
```

## Конфликты инфраструктуры (обязательно вручную)

При двустороннем sync **не** подменяйте стек монорепо автономным DEMO-стеком.

| Файл | Монорепо | Standalone |
|------|----------|------------|
| `Dockerfile` | `COPY service-g/...`, build context = корень монорепо | `COPY` из корня репо |
| `docker-compose.yml` | сервисы в корневом compose (`service-g`, внешний MySQL) | локальный compose с внутренним `mysql` |
| `nginx/` | блок `listtodo` в `nginx-gateway/nginx.conf` | урезанный `nginx/nginx.conf` |
| `.env` / DEMO-пароли | боевые/локальные секреты монорепо | публичные DEMO (`secret` / `password`) |

Правило по умолчанию:

- в **standalone** при sync из родителя — сохранить автономный `Dockerfile` / `docker-compose.yml` / `nginx`;
- в **монорепо** при `subtree pull` — **отклонить** standalone-Dockerfile и compose с внутренним MySQL; оставить монорепо-пути и внешний MySQL / gateway.

Не коммитьте локальный `.env` с не-DEMO секретами ни в один репозиторий как «демо-дефолт».

## От родителя → standalone

См. скрипт [`sync-from-parent.sh`](sync-from-parent.sh):

```bash
# в service-g-standalone
./scripts/sync-from-parent.sh /path/to/exampleProjectSail
```

Эквивалент вручную:

```bash
# в exampleProjectSail
git subtree split -P service-g -b service-g-export

# в service-g-standalone
git fetch /path/to/exampleProjectSail service-g-export
git merge FETCH_HEAD -m "Sync from parent monorepo"
```

## Чего не делать

- Не удалять `service-g/` из монорепо и не переводить на submodule.
- Не ломать корневой `docker-compose.yml` / `nginx-gateway` монорепо ради standalone-стека.
- Не делать слепой merge без проверки Dockerfile и compose.
