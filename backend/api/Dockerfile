FROM serversideup/php:8.3-fpm-nginx

# Switch to root to install PHP extensions and set permissions
USER root
RUN install-php-extensions pdo_mysql zip bcmath exif gd pcntl redis

# Configure the web document root
ENV NGINX_WEBROOT=/var/www/html/public
ENV PHP_OPCACHE_ENABLE=1

# Copy application files (as root so we can chmod next)
COPY --chown=www-data:www-data . /var/www/html

# Run database migrations once per release, before starting replicas.
ENV AUTORUN_ENABLED=false

# Switch back to www-data for security
USER www-data

# Install Composer dependencies for production
RUN composer install --no-dev --optimize-autoloader --no-interaction --no-progress

# Create the storage symlink at build time
RUN php artisan storage:link

# We DO NOT override CMD or ENTRYPOINT.
# serversideup/php uses s6-overlay internally. Overriding CMD breaks it.
