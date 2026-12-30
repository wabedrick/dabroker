#!/usr/bin/env bash
# Backs up the database, the uploaded files and .env into one encrypted file, checks that
# it can be opened, and removes copies older than BACKUP_DAYS. Run it daily as root.
#
# Settings, in /etc/dabroker-backup.conf (or the file named by BACKUP_CONFIG):
#   API_DIR=/var/www/dabroker-production/backend/api
#   BACKUP_DIR=/var/backups/dabroker
#   PASSPHRASE_FILE=/root/dabroker-backup-passphrase   (keep a copy somewhere else)
#   BACKUP_DAYS=30
#   UPLOAD_COMMAND='rclone copy "$BACKUP_FILE" remote:dabroker-backups'
set -euo pipefail
umask 077
config="${BACKUP_CONFIG:-/etc/dabroker-backup.conf}"
[[ -r "$config" ]] || { echo "Missing $config" >&2; exit 1; }
# shellcheck disable=SC1090
source "$config"
: "${API_DIR:?}" "${BACKUP_DIR:?}" "${PASSPHRASE_FILE:?}"
days="${BACKUP_DAYS:-30}"
[[ "$days" =~ ^[1-9][0-9]*$ ]] || { echo "BACKUP_DAYS must be a whole number" >&2; exit 1; }
[[ -f "$API_DIR/.env" ]] || { echo "No .env in $API_DIR" >&2; exit 1; }
[[ -s "$PASSPHRASE_FILE" ]] || { echo "The passphrase file is empty or missing" >&2; exit 1; }

setting() { sed -n "s/^$1=//p" "$API_DIR/.env" | tail -1 | tr -d '\r' | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'\$/\1/"; }
quoted() { printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"; }

mkdir -p "$BACKUP_DIR"
work="$(mktemp -d "$BACKUP_DIR/.working-XXXXXX")"
trap 'rm -rf "$work"' EXIT
# The password goes through a private file, never the command line, where others could see it.
{
  echo "[client]"
  echo "host=$(quoted "$(setting DB_HOST)")"
  echo "port=$(setting DB_PORT)"
  echo "user=$(quoted "$(setting DB_USERNAME)")"
  echo "password=$(quoted "$(setting DB_PASSWORD)")"
} > "$work/login.cnf"
database="$(setting DB_DATABASE)"
[[ "$database" =~ ^[A-Za-z0-9_]+$ ]] || { echo "Unexpected DB_DATABASE" >&2; exit 1; }

"${MYSQLDUMP:-mysqldump}" --defaults-extra-file="$work/login.cnf" --single-transaction --quick --no-tablespaces \
  --default-character-set=utf8mb4 "$database" > "$work/database.sql"
tail -c 200 "$work/database.sql" | grep -q 'Dump completed' || { echo "The database copy is incomplete" >&2; exit 1; }

file="$BACKUP_DIR/dabroker-$(date +%Y%m%d-%H%M%S).tar.gz.enc"
tar -czf - -C "$work" database.sql -C "$API_DIR" .env storage/app \
  | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass "file:$PASSPHRASE_FILE" -out "$work/backup.enc"
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$PASSPHRASE_FILE" -in "$work/backup.enc" \
  | tar -tzf - > "$work/contents"
grep -qx 'database.sql' "$work/contents" || { echo "The backup cannot be read back" >&2; exit 1; }
mv "$work/backup.enc" "$file"

if [[ -n "${UPLOAD_COMMAND:-}" ]]; then
  BACKUP_FILE="$file" bash -c "$UPLOAD_COMMAND"
else
  echo "WARNING: UPLOAD_COMMAND is not set, so this copy is only on this server." >&2
fi
# Only now: a failed run must never remove the older copies.
find "$BACKUP_DIR" -maxdepth 1 -type f -name 'dabroker-*.tar.gz.enc' -mtime "+$days" -delete
touch "$API_DIR/storage/framework/last-backup"
echo "Backed up to $file"
