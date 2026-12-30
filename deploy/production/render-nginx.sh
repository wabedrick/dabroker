#!/usr/bin/env bash
# Writes the two Nginx files for a domain. It changes nothing else on the server.
# Usage: render-nginx.sh DOMAIN OUTPUT_DIRECTORY
# Optional: APP_DIR (default /var/www/dabroker-production), PHP_SOCKET.
set -euo pipefail
domain="${1:-}"; out="${2:-}"
app="${APP_DIR:-/var/www/dabroker-production}"; socket="${PHP_SOCKET:-/run/php/php8.3-fpm.sock}"
if [[ ! "$domain" =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ || "$domain" == www.* || "$domain" == api.* ]]; then
  echo "Give the plain domain in small letters, without https://, www. or api. in front." >&2; exit 1
fi
case "$domain" in example.*|*.example|*.example.*|*duckdns.org) echo "$domain is not your production domain." >&2; exit 1;; esac
[[ -d "$out" ]] || { echo "The output directory does not exist." >&2; exit 1; }
for value in "$app" "$socket"; do
  [[ "$value" =~ ^/[A-Za-z0-9._/-]+$ ]] || { echo "Not a plain path: $value" >&2; exit 1; }
done
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for part in http https; do
  sed -e "s|__DOMAIN__|$domain|g" -e "s|__APP__|$app|g" -e "s|__PHP_SOCKET__|$socket|g" \
    "$here/nginx-$part.conf.template" > "$out/dabroker-production-$part.conf"
  echo "Wrote $out/dabroker-production-$part.conf"
done
