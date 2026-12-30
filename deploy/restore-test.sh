#!/usr/bin/env bash
# Proves that a backup works by loading it into an EMPTY test database. It never touches
# the live one: the name must end in _restore_test and the database must have no tables.
# Usage: restore-test.sh BACKUP_FILE DATABASE_restore_test MYSQL_LOGIN_FILE
#   MYSQL_LOGIN_FILE holds [client] host, user and password for the test database.
set -euo pipefail
umask 077
file="${1:?Backup file}"; database="${2:?Test database}"; login="${3:?MySQL login file}"
passphrase="${PASSPHRASE_FILE:-/root/dabroker-backup-passphrase}"
[[ "$database" =~ ^[A-Za-z0-9_]+_restore_test$ ]] || { echo "The database name must end in _restore_test" >&2; exit 1; }
client=("${MYSQL:-mysql}" --defaults-extra-file="$login" --default-character-set=utf8mb4 --batch --skip-column-names)
tables="$("${client[@]}" -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$database'" | tr -d '\r')"
[[ "$tables" == 0 ]] || { echo "$database is not empty. Nothing was changed." >&2; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$passphrase" -in "$file" | tar -xzf - -C "$work"
"${client[@]}" "$database" < "$work/database.sql"
count() { "${client[@]}" "$database" -e "SELECT COUNT(*) FROM $1" | tr -d '\r'; }
echo "Restored: $(count users) users, $(count properties) properties, $(count bookings) bookings, $(find "$work/storage/app" -type f | wc -l) files."
grep -q '^APP_KEY=base64:' "$work/.env" && echo "The encryption key is in the backup." || { echo "APP_KEY is missing from the backup" >&2; exit 1; }
