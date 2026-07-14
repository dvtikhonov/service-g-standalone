# Dockerfile — build context: корень service-g-standalone
FROM php:8.4-fpm

RUN apt-get update && apt-get install -y \
    git \
    unzip \
    libzip-dev \
    libicu-dev \
    libsqlite3-dev \
    curl \
    ca-certificates \
    && docker-php-ext-install zip pdo_mysql pdo_sqlite intl \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

COPY --from=composer:latest /usr/bin/composer /usr/bin/composer

WORKDIR /var/www/html

COPY composer.json composer.lock ./

# Локальный/демо-стек по умолчанию ставит require-dev (phpunit → `php artisan test`).
# Production-сборка: docker compose build --build-arg COMPOSER_DEV=0
ARG COMPOSER_DEV=1

# Без --prefer-dist: при HTTP 400 на codeload.github.com Composer может клонировать из git.
RUN COMPOSER_FLAGS="--no-interaction --optimize-autoloader --no-progress --no-scripts"; \
    if [ "$COMPOSER_DEV" = "0" ]; then COMPOSER_FLAGS="$COMPOSER_FLAGS --no-dev"; fi; \
    for attempt in 1 2 3; do \
      composer install $COMPOSER_FLAGS \
      && break; \
      if [ "$attempt" = 3 ]; then exit 1; fi; \
      sleep 10; \
    done

COPY . .

RUN mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views bootstrap/cache \
    && chown -R www-data:www-data storage bootstrap/cache

RUN composer run-script post-autoload-dump

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

EXPOSE 8000
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["php", "artisan", "serve", "--host=0.0.0.0", "--port=8000"]
