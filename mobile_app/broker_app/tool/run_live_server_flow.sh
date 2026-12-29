#!/usr/bin/env bash
# Starts a throwaway server on this computer and runs live_server_flow.dart
# against it. It has its own database, files and mail log in a temporary
# folder. The database, storage and mail settings in .env are not used.
set -euo pipefail

app="$(cd "$(dirname "$0")/.." && pwd)"
api="$app/../../backend/api"
work="$(mktemp -d)"
port="${LIVE_PORT:-8899}"
native() { command -v cygpath >/dev/null && cygpath -m "$1" || echo "$1"; }
mkdir -p "$work"/storage/{app/public,app/private,logs,framework/{cache/data,sessions,views,testing}}
touch "$work/live.sqlite"

export APP_ENV=testing APP_DEBUG=false APP_URL="http://127.0.0.1:$port" APP_CONFIG_CACHE="$(native "$work")/config.php"
export APP_KEY="base64:$(head -c 32 /dev/urandom | base64)"
export DB_CONNECTION=sqlite DB_DATABASE="$(native "$work")/live.sqlite" DB_URL=
export LARAVEL_STORAGE_PATH="$(native "$work")/storage"
export CACHE_STORE=file QUEUE_CONNECTION=sync SESSION_DRIVER=file BROADCAST_CONNECTION=null SCOUT_DRIVER=database
export MAIL_MAILER=log LOG_CHANNEL=single LOG_LEVEL=debug LISTING_PHOTO_DISK=public MARKETPLACE_EVIDENCE_DISK=private
export FLUTTERWAVE_SECRET_KEY= OPENAI_API_KEY= FIREBASE_CREDENTIALS=
export MARKETPLACE_ENFORCE_VERIFICATION=true
export LEGAL_NAME="Example Company" LEGAL_ADDRESS="1 Example Road, Kampala" LEGAL_SERVICE_PROVIDERS="Example Hosting"
export SUPPORT_EMAIL=help@example.test
export ADMIN_EMAIL=staff@example.com ADMIN_PASSWORD=Example-password-1
POLICIES_APPROVED_VERSION="$(sed -n "s/.*'version' => '\([^']*\)'.*/\1/p" "$api/config/policies.php")"
export POLICIES_APPROVED_VERSION

php=(php -d variables_order=EGPCS -d extension=gd)
server=
cleanup() {
  [ -n "$server" ] && kill "$server" 2>/dev/null
  [ "${LIVE_KEEP:-}" ] && echo "Kept: $work" || rm -rf "$work"
}
trap cleanup EXIT

cd "$api"
used="$("${php[@]}" -r 'require "vendor/autoload.php"; $app = require "bootstrap/app.php"; $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap(); echo config("database.connections.".config("database.default").".database");')"
[ "$used" = "$DB_DATABASE" ] || { echo "The throwaway database would not be used; stopping."; exit 1; }
"${php[@]}" artisan migrate --force >/dev/null
"${php[@]}" artisan db:seed --class=BasePermissionsSeeder --force >/dev/null
"${php[@]}" artisan db:seed --class=DemoAdminSeeder --force >/dev/null
# The router script expects to start in the public folder.
cd public
"${php[@]}" -S "127.0.0.1:$port" -t . ../vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php >"$work/server.log" 2>&1 &
server=$!
for _ in $(seq 40); do curl -fs "http://127.0.0.1:$port/up" >/dev/null && break; sleep 0.5; done

cd "$app"
flutter test --no-pub tool/live_server_flow.dart \
  --dart-define=LIVE_SERVER="http://127.0.0.1:$port" \
  --dart-define=LIVE_MAIL_LOG="$(native "$work")/storage/logs/laravel.log" \
  --dart-define=LIVE_PHOTO="$(native "$app")/assets/images/welcome_property.webp"
