#!/bin/sh
set -e

echo "=== Starting dabroker-backend-api ==="

# Storage symlink — use || true so a pre-existing link doesn't abort boot
echo "[1/3] Creating storage symlink..."
php artisan storage:link --force || echo "WARNING: storage:link failed (non-fatal)"

# Config & route cache — if these fail (e.g. bad env var reference) we
# skip them so the app still boots in an uncached state rather than dying
echo "[2/3] Caching config..."
php artisan config:cache || echo "WARNING: config:cache failed, running without cache"

echo "[3/3] Caching routes..."
php artisan route:cache || echo "WARNING: route:cache failed, running without cache"

echo "=== Handing off to web server ==="
exec /start.sh
