# service-g-standalone — To-Do List

Автономный репозиторий приложения **To-Do List**: **Laravel 13 API** + **Nuxt 3** (Vue 3) + **nginx** + **Redis** + **внутренний MySQL**. Авторизация — **Laravel Sanctum** (cookie + CSRF).

После `docker compose up` UI: [http://listtodo.localhost:8180](http://listtodo.localhost:8180) — без ручной настройки БД и без создания пользователей.

| Документ | Назначение |
|---|---|
| [OpenAPI 3.0](docs/openapi.yaml) | Контракт API (auth + tasks) |
| [scripts/sync-from-parent.sh](scripts/sync-from-parent.sh) | Подтянуть `service-g/` из монорепо |
| [scripts/sync-to-parent.md](scripts/sync-to-parent.md) | Обратный sync в exampleProjectSail |

Порты (не пересекаются с монорепо): gateway **8180**, Laravel **8188**, Nuxt **3100**. Заданы дефолтами в `docker-compose.yml` и в `.env.example` (`GATEWAY_PORT` / `APP_PORT` / `NUXT_PORT`). MySQL наружу не публикуется.

### DEMO-вход (сразу после compose up)

| Email | Пароль | Роль |
|---|---|---|
| `admin@example.com` | `password` | admin |
| `user@example.com` | `password` | user |

MySQL (DEMO only, не для production): root / `secret`, БД `service_g_db`. Регистрация через UI для демо не обязательна.

---

## Быстрый старт (DEMO)

```bash
# клон
git clone https://github.com/dvtikhonov/service-g-standalone.git
cd service-g-standalone

# hosts (один раз)
# 127.0.0.1 listtodo.localhost

docker compose up --build
```

Entrypoint сам дождётся MySQL, применит миграции и при `DEMO_SEED=true` засеет пользователей. Откройте [http://listtodo.localhost:8180](http://listtodo.localhost:8180) и войдите как `admin@example.com` / `password`.

Шаблон окружения: [`.env.example`](.env.example) (публичные DEMO-дефолты, включая порты). Compose подхватывает его через `env_file`; отдельный `.env` для первого запуска не обязателен — порты уже в дефолтах `docker-compose.yml`.

Остановка: `docker compose down`. Данные MySQL — в volume `service-g-mysql-data`.

---

## Синхронизация с монорепо

Каноничный поток: **разработка в этом репозитории**; периодический sync; в монорепо правки `service-g/` — точечно или через обратный subtree.

**Из родителя → сюда:**

```bash
./scripts/sync-from-parent.sh /path/to/exampleProjectSail
```

**Отсюда → родитель** (команды в монорепо) — см. [`scripts/sync-to-parent.md`](scripts/sync-to-parent.md) или `./scripts/push-to-parent.sh`.

При sync вручную сохраняйте инфраструктуру каждого репо: в standalone — Dockerfile/compose с внутренним MySQL; в монорепо — пути `service-g/` и внешний MySQL / gateway. Не коммитьте не-DEMO секреты.

---

## Возможности

| Область | Реализовано |
|---|---|
| Auth API (`/api/auth/*`, `/api/user`) | Sanctum cookie session, rate limit входа |
| CRUD задач (`/api/tasks`) | Фильтр, поиск, сортировка, пагинация |
| Роли `user` / `admin` | user — только свои задачи; admin — просмотр всех, редактирование и удаление только своих |
| Backend-слои | DTO, Enum, Form Request, Service, Repository, Policy, DI |
| Nuxt UI (`/tasks`) | CRUD, debounce-поиск, sync с URL query, пагинация |
| Тесты | Feature `AuthApiTest`, `TaskApiTest`; Vitest (`TaskList`, `TaskForm`, `useTasks`, auth middleware) |
| OpenAPI | `docs/openapi.yaml`, HTTP `GET /api/docs/openapi.yaml` |

### Nuxt 3 = Vue 3

**Nuxt 3 построен на Vue 3** (SFC, `<script setup>`, composables, file-based routing). Единственный фронтенд — `nuxt-app/`.

---

## Архитектура

```mermaid
flowchart LR
  subgraph gateway [nginx listtodo.localhost:8180]
    NuxtRoutes["/ → Nuxt 3"]
    ApiRoutes["/api/* /sanctum/* → Laravel"]
  end
  Laravel["app :8188"]
  Nuxt["nuxt :3100"]
  MySQL["mysql :3306 service_g_db"]
  Redis["redis"]
  NuxtRoutes --> Nuxt
  ApiRoutes --> Laravel
  Nuxt -->|"credentials + CSRF"| Laravel
  Laravel --> MySQL
  Laravel --> Redis
```

Один origin `listtodo.localhost:8180` — Sanctum cookies без CORS-прокси: nginx (`nginx/nginx.conf`) направляет `/` в Nuxt, `/api/` и `/sanctum/` — в Laravel.

### Sanctum flow в Nuxt

1. `GET /sanctum/csrf-cookie` (не `/api`) — через `useApi().rootFetch`.
2. `POST /api/auth/login` или `/api/auth/register` с заголовком `X-XSRF-TOKEN` из cookie `XSRF-TOKEN`.
3. Далее `GET /api/user`, `GET/POST/PATCH/DELETE /api/tasks` с `credentials: 'include'`.

Реализация клиента: `nuxt-app/composables/useApi.ts`, `nuxt-app/composables/useAuth.ts`, `nuxt-app/composables/useUnauthorizedHandler.ts`, `nuxt-app/plugins/api-auth.client.ts` (редирект на `/login` при 401).

### Маршрутизация

| Путь | Куда | Авторизация |
|---|---|---|
| `http://listtodo.localhost:8180/` | Nuxt UI (через gateway) | Sanctum (cookie) |
| `http://listtodo.localhost:8180/tasks` | Список задач (Nuxt) | `auth` middleware |
| `http://listtodo.localhost:8180/api/*` | Laravel API | по эндпоинту |
| `http://listtodo.localhost:8180/sanctum/*` | Laravel Sanctum | публичный (CSRF cookie) |
| `http://listtodo.localhost:8180/api/docs/openapi.yaml` | OpenAPI-спецификация | публичный |
| `http://localhost:8188/` | Laravel API напрямую (JSON info) | — |
| `http://localhost:8188/login` | Тестовая HTML-форма входа (Blade, без Nuxt) | публичный |
| `http://localhost:8188/register` | Тестовая HTML-форма регистрации (Blade) | публичный |
| `http://localhost:8188/up` | Health check | публичный |
| `http://localhost:3100/` | Nuxt напрямую (без same-origin API) | для отладки UI |

Для полного сценария auth + API используйте **gateway** (`listtodo.localhost:8180`), а не прямой порт Nuxt `:3100`.

### Nuxt-страницы

| Путь | Файл | Описание |
|---|---|---|
| `/` | `pages/index.vue` + `nuxt.config.ts` (`routeRules`) | Редирект на `/login` |
| `/login` | `pages/login.vue` | Форма входа/регистрации |
| `/register` | `pages/register.vue` | Редирект на `/login?register=1` |
| `/tasks` | `pages/tasks/index.vue` | CRUD задач, фильтры, поиск, пагинация |
| `/listtodos` | `pages/listtodos/index.vue` | Редирект на `/tasks` (обратная совместимость) |

Middleware `middleware/auth.ts` перенаправляет неавторизованных на `/login`.

---

## Разработка и тесты

Сервисы compose: `app`, `nuxt`, `gateway`, `redis`, `mysql`.

При старте `app` entrypoint (`docker-entrypoint.sh`):

1. ждёт healthy MySQL;
2. `composer install` при отсутствии `vendor/`;
3. `key:generate`, если нет ключа;
4. `migrate --force`;
5. `db:seed --force` при `DEMO_SEED=true` (по умолчанию в compose).

| Окружение | БД |
|---|---|
| Docker DEMO | внутренний MySQL `service_g_db` (`DB_HOST=mysql`, пароль `secret`) |
| PHPUnit | SQLite `:memory:` (`phpunit.xml`) |
| Тестовая MySQL (опционально) | `service_g_db_testing` через `docker/mysql/init` |

Полезные команды:

```bash
docker compose exec app php artisan migrate
docker compose exec app php artisan db:seed
docker compose exec app php artisan migrate:fresh --seed
docker compose exec app php artisan test --env=testing
docker compose exec nuxt npm run test
docker compose exec nuxt npm run build
```

Исходники Nuxt: `nuxt-app/`. `NUXT_PUBLIC_API_BASE` пустой — same-origin `/api` через gateway.

Отладка API без Nuxt: [http://localhost:8188/login](http://localhost:8188/login).

#### Laravel API — Unit-тесты

| Файл | Сценарий |
|---|---|
| `tests/Unit/ExampleTest.php` | Smoke-тест PHPUnit (`test_that_true_is_true`) |

Отдельных unit-тестов доменных классов (Service, Repository, Policy) нет — бизнес-логика покрыта feature-тестами API.

#### Laravel API — Feature-тесты

Все feature-тесты используют `RefreshDatabase` (SQLite `:memory:`), trait `MakesStatefulApiRequests` (Sanctum cookie + CSRF, как в Nuxt).

**`tests/Feature/AuthApiTest.php` — авторизация**

| Тест | Что проверяет |
|---|---|
| `test_guest_cannot_access_user_endpoint` | Гость → `GET /api/user` → `401` |
| `test_user_can_register` | `POST /api/auth/register` → `201`, запись в `users` |
| `test_user_can_login_with_valid_credentials` | Успешный вход → `200`, `assertAuthenticatedAs` |
| `test_user_cannot_login_with_invalid_password` | Неверный пароль → `422` на `email`, сессия не открыта |
| `test_authenticated_user_can_fetch_profile` | `GET /api/user` для авторизованного → профиль в JSON |
| `test_authenticated_user_can_logout` | `POST /api/auth/logout` → `200`, сессия завершена |
| `test_login_is_throttled_after_five_failed_attempts` | После 5 неудачных попыток — throttle на `email` |

**`tests/Feature/TaskApiTest.php` — CRUD, роли, фильтры**

| Группа | Тесты | Что проверяет |
|---|---|---|
| Доступ | `test_guest_cannot_access_tasks_index`, `test_guest_cannot_create_task` | Гость → `401` |
| Создание | `test_user_can_create_task` | `POST /api/tasks` → `201`, `user_id` = текущий пользователь |
| Валидация | `test_create_task_validates_title_min_length`, `test_create_task_requires_due_date`, `test_create_task_rejects_empty_due_date` | `title` ≥ 3 символов, обязательный `due_date` → `422` |
| Изоляция user | `test_user_sees_only_own_tasks_in_list`, `test_user_cannot_view_other_users_task`, `test_user_cannot_update_other_users_task`, `test_user_cannot_delete_other_users_task` | User видит и меняет только свои задачи → чужие `403` |
| CRUD владельца | `test_user_can_update_and_delete_own_task` | `PATCH` и `DELETE` своей задачи → `200` / `204` |
| Роль admin | `test_admin_sees_all_tasks_in_list`, `test_admin_cannot_update_or_delete_other_users_task`, `test_admin_list_includes_owner_name` | Admin видит все задачи + `owner_name`; чужие задачи не редактирует/не удаляет |
| Ошибки | `test_show_returns_not_found_for_missing_task` | Несуществующий id → `404` |
| Список | `test_user_can_filter_tasks_by_status`, `test_user_can_search_tasks_by_title_and_description`, `test_user_can_sort_tasks_by_due_date`, `test_user_can_paginate_tasks` | Query: `status`, `search`, `sort`/`direction`, `page`/`per_page` |

#### Nuxt — frontend-тесты (Vitest)

Каталог `nuxt-app/test/nuxt/`. Запуск через `@nuxt/test-utils` (`mountSuspended`, `mockNuxtImport`).

**`auth.middleware.nuxt.spec.ts` — защита маршрутов**

| Сценарий | Ожидание |
|---|---|
| Путь `/login`, `/register` | Сессия не проверяется, редиректа нет |
| `/tasks`, сессия не проверена | Вызывается `fetchUser` |
| `/tasks`, пользователь не авторизован | Редирект на `/login` |
| `/tasks`, пользователь авторизован | Пропуск без редиректа |

**`unauthorized-handler.nuxt.spec.ts` — обработка HTTP 401**

| Сценарий | Ожидание |
|---|---|
| 401 на `/api/auth/login`, `/sanctum/csrf-cookie`, `/api/user` | Игнорируется (без сброса сессии и редиректа) |
| 401 на `/api/tasks` | Сброс `user`, редирект на `/login` |
| 401 на `/api/tasks`, уже на `/login` | Повторный редирект не выполняется |

**`useTasks.nuxt.spec.ts` — composable списка задач**

| Сценарий | Ожидание |
|---|---|
| `buildTasksQueryString` без параметров | Пустая строка |
| Сборка query из фильтров | Корректный URL-encoding (`status`, `search`, `sort`, `page`, `per_page`) |
| `page=1`, `per_page=5` | Не попадают в query (значения по умолчанию) |
| `fetchTasks` успех | Вызов `apiFetch` с query; сохранение `data`, `meta`, сброс `loading`/`listError` |
| `fetchTasks` ошибка API | `listError` с сообщением, `tasks` = `[]` |

**`TaskList.nuxt.spec.ts` — отображение списка**

| Сценарий | Ожидание |
|---|---|
| Пустой список | Empty state «Задач пока нет» |
| Ошибка API (`listError`) | Блок ошибки + кнопка «Повторить» (emit `retry`) |
| `loading=true` | Skeleton (`aria-busy`), без empty state |
| Список с задачами | Title, description, кнопки «Изменить»/«Удалить» |
| Чужая задача (role `user`) | Кнопки управления скрыты |
| Чужая задача (role `admin`) | Кнопки видны, но `disabled` |

**`TaskForm.nuxt.spec.ts` — валидация формы создания/редактирования**

| Сценарий | Ожидание |
|---|---|
| `title` < 3 символов | Ошибка, `submit` не эмитится |
| Пустой `due_date` | «Укажите срок выполнения», `submit` не эмитится |
| Дата в прошлом | «Срок не может быть в прошлом», `submit` не эмитится |
| Режим редактирования (`requireChanges`) | Кнопка «Сохранить» disabled, пока поля не изменены |
| Возврат к исходным значениям | Кнопка снова disabled |
| Валидные данные | Emit `submit` с `title`, `description`, `due_date`, `status` |

---

## OpenAPI

Спецификация: [`docs/openapi.yaml`](docs/openapi.yaml).

**Просмотр через HTTP:**

```text
http://listtodo.localhost:8180/api/docs/openapi.yaml
```

**Swagger UI:** откройте [editor.swagger.io](https://editor.swagger.io/) или https://jdegre.github.io/editor/ , меню **File → Import URL** и укажите URL выше (или импортируйте локальный файл).

Описаны все эндпоинты auth и tasks, query-параметры списка, схемы запросов/ответов и коды ошибок `401` / `403` / `404` / `422`.

---

## API-контракт

Базовый префикс: `/api`. Авторизация — **Sanctum stateful** (session cookie), не Bearer token.

Перед state-changing запросами (`POST`, `PUT`, `PATCH`, `DELETE`) клиент должен получить CSRF-cookie:

```http
GET /sanctum/csrf-cookie
```

### Авторизация

В монорепозитории **два разных сценария** авторизации — они не взаимозаменяемы:

| Сценарий | Где | Механизм |
|---|---|---|
| Центральный вход + микросервисы | `main-app` → gateway → `service-a` / `service-b` / `service-c` | **Passport (JWT)** в заголовке `Authorization: Bearer …`; nginx делает `auth_request` к `/api/auth/verify`, сервисы получают `X-User-Id` |
| Автономное SPA на своём домене | `service-d`, **service-g** | **Sanctum** (session cookie + CSRF) на том же origin, без `auth_request` на gateway |

**service-g** — отдельное приложение со **своей** БД пользователей (`service_g_db`), фронтенд (Nuxt) и API (Laravel) отдаются с **одного origin** (`listtodo.localhost:8180`). Для такой схемы Sanctum — рекомендуемый и наименее затратный вариант в Laravel.

**Почему Sanctum**

1. **Same-origin SPA.** Nuxt и `/api/*` идут через один хост gateway — cookie-сессия работает без CORS-танцев и без хранения токена в `localStorage` / `sessionStorage` (меньше риск утечки при XSS).
2. **Встроенная защита.** Sanctum даёт CSRF (`/sanctum/csrf-cookie` + `X-XSRF-TOKEN`) и HttpOnly-cookie из коробки; для JWT клиент сам отвечает за хранение, обновление и передачу токена.
3. **Мгновенный logout.** Сессия в БД (`sessions`) — `POST /api/auth/logout` сразу инвалидирует доступ. JWT до истечения `exp` остаётся валидным, пока не вводить blacklist / короткий TTL и refresh-flow.
4. **Нет связи с `main-app`.** Пользователи To-Do List не проходят через Passport `main-app`; подключать центральный JWT-поток (отдельный login, обмен токена, синхронизация `users`) для изолированного каркаса избыточно.
5. **Gateway без `auth_request`.** Блок `listtodo.*` в `nginx-gateway/nginx.conf` проксирует `/` → Nuxt и `/api/`, `/sanctum/` → Laravel **без** проверки Bearer — сессионные cookie корректно ходят в рамках одного домена; JWT-паттерн проекта рассчитан на маршруты `/api/a/`, `/api/b/`, `/api/c/`.

**Когда JWT был бы уместен:** мобильное приложение без cookie, публичный API для сторонних клиентов, несколько несвязанных origin без общего домена, единый SSO через `main-app` с передачей Bearer в downstream-сервисы.

В этом сервисе клиент использует **Sanctum stateful** (session cookie), не Bearer token — см. [Laravel Sanctum SPA Authentication](https://laravel.com/docs/sanctum#spa-authentication).

| Метод | Путь | Тело запроса | Ответ | Auth |
|---|---|---|---|---|
| `POST` | `/api/auth/register` | `name`, `email`, `password`, `password_confirmation` | `201` + `{ "user": { "id", "name", "email", "role" } }` | — |
| `POST` | `/api/auth/login` | `email`, `password` | `200` + `{ "user": { "id", "name", "email", "role" } }` | — |
| `POST` | `/api/auth/logout` | — | `200` + `{ "message": "Logged out." }` | `auth:sanctum` |
| `GET` | `/api/user` | — | `200` + `{ "user": { "id", "name", "email", "role" } }` | `auth:sanctum` |

**Ошибки валидации:** `422` + `{ "message": "...", "errors": { "field": ["..."] } }`.

**Неавторизованный доступ:** `401`. **Нет прав (policy):** `403`.

**Rate limit входа:** после 5 неудачных попыток — `422` с throttle на поле `email`.

Пример входа через gateway:

```bash
curl -c cookies.txt -b cookies.txt \
  -H "Accept: application/json" \
  -H "Origin: http://listtodo.localhost:8180" \
  http://listtodo.localhost:8180/sanctum/csrf-cookie

curl -c cookies.txt -b cookies.txt \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -H "Origin: http://listtodo.localhost:8180" \
  -X POST http://listtodo.localhost:8180/api/auth/login \
  -d '{"email":"user@example.com","password":"password"}'
```

### Задачи

REST: `Route::apiResource('tasks', TaskController::class)` за middleware `auth:sanctum`.

| Метод | Путь | Описание | Auth |
|---|---|---|---|
| `GET` | `/api/tasks` | Список с фильтрами и пагинацией | `auth:sanctum` |
| `POST` | `/api/tasks` | Создание (`user_id` = текущий пользователь) | `auth:sanctum` |
| `GET` | `/api/tasks/{id}` | Одна задача | `auth:sanctum` |
| `PUT` / `PATCH` | `/api/tasks/{id}` | Обновление | `auth:sanctum` |
| `DELETE` | `/api/tasks/{id}` | Удаление (`204 No Content`) | `auth:sanctum` |

**Query-параметры `GET /api/tasks`:**

| Параметр | Значения | По умолчанию |
|---|---|---|
| `status` | `pending`, `in_progress`, `completed` | — |
| `search` | строка (LIKE по title/description) | — |
| `sort` | `due_date`, `status`, `created_at` | `created_at` |
| `direction` | `asc`, `desc` | `desc` |
| `page` | integer ≥ 1 | `1` |
| `per_page` | 1–100 | `5` |

**Схема `tasks`:**

| Поле | Тип | Описание |
|---|---|---|
| `id` | bigint PK | |
| `user_id` | FK → `users` | владелец; `cascadeOnDelete` |
| `title` | string(255) | 3–255 символов |
| `description` | text | nullable |
| `due_date` | date | nullable; при создании/обновлении — не раньше сегодня |
| `status` | enum | `pending`, `in_progress`, `completed` |
| `created_at`, `updated_at` | timestamps | |

**Пример `POST /api/tasks`:**

```json
{
  "title": "Купить молоко",
  "description": "2 литра",
  "due_date": "2026-07-20",
  "status": "pending"
}
```

**Пример `GET /api/tasks`:**

```json
{
  "data": [
    {
      "id": 1,
      "title": "Купить молоко",
      "description": "2 литра",
      "due_date": "2026-07-20",
      "status": "pending",
      "user_id": 2,
      "created_at": "2026-07-12T12:00:00+00:00",
      "updated_at": "2026-07-12T12:00:00+00:00"
    }
  ],
  "meta": {
    "current_page": 1,
    "last_page": 1,
    "per_page": 5,
    "total": 1
  }
}
```

Для **admin** в списке дополнительно возвращается `owner_name`. Чужие задачи для **user** — `403` (policy). **admin** не может редактировать и удалять чужие задачи (`PATCH`/`PUT`/`DELETE` → `403`).

---

## Структура каталогов

```
.
├── app/
│   ├── Contracts/              # DI-контракты (Auth, Task, Session, RateLimiter)
│   ├── DTO/
│   │   ├── Auth/
│   │   └── Task/
│   ├── Enums/
│   │   ├── TaskStatus.php
│   │   └── UserRole.php
│   ├── Http/
│   │   ├── Controllers/Api/
│   │   │   ├── AuthController.php
│   │   │   └── TaskController.php
│   │   └── Requests/
│   │       ├── Auth/
│   │       └── Task/
│   ├── Models/
│   │   ├── Task.php
│   │   └── User.php
│   ├── Policies/
│   │   └── TaskPolicy.php
│   ├── Providers/
│   │   └── AppServiceProvider.php
│   ├── Repositories/
│   │   ├── Task/EloquentTaskRepository.php
│   │   └── User/EloquentUserRepository.php
│   └── Services/
│       ├── Auth/                 # AuthService, LoginRateLimiter, SessionManager
│       └── Task/                 # TaskService, TaskAuthorizer
├── database/
│   ├── factories/
│   ├── migrations/
│   └── seeders/DatabaseSeeder.php
├── docker-compose.yml            # app, nuxt, gateway, redis, mysql (DEMO)
├── docker-entrypoint.sh          # wait MySQL / composer / migrate / DEMO seed
├── Dockerfile
├── nginx/                        # gateway listtodo.localhost
├── scripts/
│   ├── sync-from-parent.sh
│   ├── sync-to-parent.md
│   └── push-to-parent.sh
├── docs/openapi.yaml
├── nuxt-app/
│   ├── assets/css/main.css
│   ├── components/               # TaskToolbar, TaskList, TaskForm, TaskModal, AppSpinner
│   ├── composables/              # useApi, useAuth, useTasks, useUnauthorizedHandler
│   ├── layouts/default.vue
│   ├── middleware/auth.ts
│   ├── pages/                    # login, tasks, register, listtodos
│   ├── plugins/api-auth.client.ts
│   ├── types/
│   ├── utils/tasksQuery.ts
│   ├── docker-entrypoint.sh      # npm ci / npm run dev
│   └── test/nuxt/                # Vitest
├── resources/views/
│   └── test-login.blade.php      # тестовые формы /login, /register на :8188
├── routes/
│   ├── api.php
│   └── web.php
└── tests/
    ├── Feature/
    │   ├── AuthApiTest.php
    │   └── TaskApiTest.php
    ├── Unit/ExampleTest.php
    └── Support/MakesStatefulApiRequests.php
```

---

## Критерии приёмки (чеклист)

### Инфраструктура и запуск

- [x] `docker compose up --build` — UI на `listtodo.localhost:8180` без ручной настройки БД
- [x] Entrypoint `app`: wait MySQL, `composer install`, `key:generate`, `migrate --force`, DEMO seed
- [x] DEMO-пользователи `admin@example.com` / `user@example.com` (пароль `password`) сразу после up

### Backend

- [x] Auth API: `/api/auth/*`, `/api/user` через Sanctum cookie
- [x] CRUD `/api/tasks` с валидацией (Form Requests → DTO)
- [x] Слои: Service, Repository, Policy, DI через контракты
- [x] Роли: user — только свои задачи; admin — просмотр всех, редактирование и удаление только своих
- [x] Фильтр `status`, поиск `search`, сортировка, пагинация
- [x] Коды ошибок: `401`, `403`, `404`, `422`
- [x] Feature-тесты `TaskApiTest`, `AuthApiTest` на SQLite `:memory:`
- [x] `docker compose exec app php artisan test --env=testing` — green

### Frontend (Nuxt)

- [x] Страница `/tasks`: create, edit, delete
- [x] Фильтр по status, сортировка, debounce-поиск 300ms + sync с URL query
- [x] Пагинация (backend meta + UI prev/next)
- [x] Edit/delete активны только для владельца; у admin на чужих задачах кнопки видны, но disabled
- [x] Ошибки 401/403/422 отображаются в UI
- [x] `npm run test` (Vitest) — green (`docker compose exec nuxt npm run test`)

### Документация

- [x] OpenAPI: `docs/openapi.yaml` + `GET /api/docs/openapi.yaml`
- [x] README: auth-подход, команды, тестовые пользователи, таблица API

### Ручная проверка (рекомендуется перед сдачей)

- [ ] Login → список задач → create → edit status → delete
- [ ] Вход как `user@example.com` — не видны чужие задачи, нет edit/delete на них
- [ ] Вход как `admin@example.com` — видны все задачи, `owner_name` в списке; на чужих задачах кнопки «Изменить»/«Удалить» disabled
- [ ] Поиск и фильтры отражаются в URL (`?search=&status=&sort=&page=`)
- [ ] Swagger UI импортирует `http://listtodo.localhost:8180/api/docs/openapi.yaml`

---

## Полезные ссылки

- [Laravel Sanctum SPA Authentication](https://laravel.com/docs/sanctum#spa-authentication)
- [Nuxt 3 Documentation](https://nuxt.com/docs)
- [OpenAPI Specification](https://swagger.io/specification/)
- Репозиторий: https://github.com/dvtikhonov/service-g-standalone
