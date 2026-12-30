FROM php:8.5-cli-alpine AS base
RUN apk add --no-cache bash git unzip libzip-dev oniguruma-dev postgresql-dev \
 && docker-php-ext-install pdo pdo_mysql pdo_pgsql mbstring zip bcmath
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
WORKDIR /app

FROM base AS deps
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-scripts --prefer-dist

FROM base AS build
COPY --from=deps /app/vendor ./vendor
COPY . .

FROM base AS runtime
COPY --from=build /app /app
RUN addgroup -S app && adduser -S app -G app && chown -R app:app /app
USER app
EXPOSE 8000
# Laravel's built-in health route (bootstrap/app.php: health '/up'); busybox wget ships with alpine.
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD wget -qO /dev/null http://127.0.0.1:8000/up || exit 1
CMD ["php", "artisan", "serve", "--host=0.0.0.0", "--port=8000"]

FROM base AS test
USER root
COPY composer.json composer.lock ./
RUN composer install --no-interaction --no-scripts --prefer-dist
COPY app ./app
COPY bootstrap ./bootstrap
COPY config ./config
COPY database ./database
COPY lang ./lang
COPY public ./public
COPY resources ./resources
COPY routes ./routes
COPY tests ./tests
COPY artisan ./
COPY .env.ci .env
COPY phpunit.xml psalm.xml rector.php phpstan.neon ./
RUN php artisan key:generate --ansi \
 && addgroup -S app && adduser -S app -G app \
 && chown -R app:app /app
USER app
CMD ["sh", "-c", "php artisan migrate --force && vendor/bin/pest"]
