# Stage 1: Composer dependencies
FROM composer:2 AS composer

WORKDIR /app

COPY app/composer.json app/composer.lock ./

RUN composer install \
    --no-dev \
    --no-interaction \
    --prefer-dist \
    --optimize-autoloader \
    --no-scripts

# Stage 2: PHP runtime
FROM php:8.4-fpm-alpine

RUN docker-php-ext-install pdo_mysql bcmath opcache

WORKDIR /var/www/html

COPY app/ .

COPY --from=composer /app/vendor ./vendor

RUN chown -R www-data:www-data storage bootstrap/cache

# Clear old Laravel package cache
RUN rm -f bootstrap/cache/packages.php bootstrap/cache/services.php \
    && php artisan package:discover --ansi
USER www-data
EXPOSE 9000

CMD ["php-fpm"]
