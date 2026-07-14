#!/bin/sh
set -e

mkdir -p storage/logs storage/framework/cache/data storage/framework/sessions storage/framework/views bootstrap/cache

touch storage/logs/laravel.log

chown -R www-data:www-data storage bootstrap/cache 2>/dev/null || true

# Полный composer install, если vendor нет или (не production) нет phpunit после --no-dev образа.
if [ ! -f vendor/autoload.php ]; then
    echo "vendor/autoload.php not found — running composer install..."
    composer install --no-interaction --optimize-autoloader --no-progress
elif [ "${APP_ENV:-local}" != "production" ] && [ ! -f vendor/bin/phpunit ]; then
    echo "phpunit missing (require-dev) — running composer install for APP_ENV=${APP_ENV}..."
    composer install --no-interaction --optimize-autoloader --no-progress
fi

# DEMO: без смонтированного .env — берём публичные дефолты из .env.example.
if [ ! -f .env ] && [ -f .env.example ]; then
    echo "No .env found — copying .env.example (DEMO defaults)."
    cp .env.example .env
fi

# Ждём MySQL (compose healthcheck + запас на гонки при первом старте).
if [ "${DB_CONNECTION:-mysql}" = "mysql" ] && [ -n "${DB_HOST:-}" ]; then
    echo "Waiting for MySQL at ${DB_HOST}:${DB_PORT:-3306}..."
    i=0
    while [ "$i" -lt 60 ]; do
        if php -r '
            $host = getenv("DB_HOST") ?: "mysql";
            $port = getenv("DB_PORT") ?: "3306";
            $user = getenv("DB_USERNAME") ?: "root";
            $pass = getenv("DB_PASSWORD") !== false ? getenv("DB_PASSWORD") : "secret";
            try {
                new PDO("mysql:host={$host};port={$port}", $user, $pass);
                exit(0);
            } catch (Throwable $e) {
                exit(1);
            }
        ' 2>/dev/null; then
            echo "MySQL is ready."
            break
        fi
        i=$((i + 1))
        sleep 1
    done
    if [ "$i" -ge 60 ]; then
        echo "ERROR: MySQL at ${DB_HOST}:${DB_PORT:-3306} did not become ready in time." >&2
        exit 1
    fi
fi

# APP_KEY: достаточно ключа из env compose ИЛИ из .env / .env.example.
need_key=1
if [ -n "${APP_KEY:-}" ] && printf '%s' "${APP_KEY}" | grep -qE '^base64:'; then
    need_key=0
fi
if [ -f .env ] && grep -qE '^APP_KEY=base64:' .env; then
    need_key=0
fi

if [ "$need_key" -eq 1 ]; then
    if [ -f .env ]; then
        env_owner="$(stat -c '%u' .env 2>/dev/null || echo '')"
        if [ -n "$env_owner" ] && [ "$(id -u)" != "$env_owner" ]; then
            su -s /bin/sh -c 'php artisan key:generate --force --no-interaction' "#${env_owner}" 2>/dev/null \
                || php artisan key:generate --force --no-interaction || true
        else
            php artisan key:generate --force --no-interaction || true
        fi
    else
        php artisan key:generate --force --no-interaction || true
    fi
fi

echo "Running migrations..."
php artisan migrate --force

# DEMO_SEED=true по умолчанию: демо-пользователи после migrate (идемпотентно в DatabaseSeeder).
demo_seed="${DEMO_SEED:-true}"
case "$demo_seed" in
    true|TRUE|1|yes|YES)
        echo "DEMO_SEED=${demo_seed} — seeding demo users (admin@example.com / password)..."
        php artisan db:seed --force
        ;;
    *)
        echo "DEMO_SEED=${demo_seed} — skipping db:seed."
        ;;
esac

exec "$@"
