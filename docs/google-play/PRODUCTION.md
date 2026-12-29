# Production server: checks, updates and rollback

For the person who runs the server. Nothing here has been run on the live server. The addresses and service names come from earlier project documents, so check them first.

## Check the server

After updating, run this on the server. It never prints a secret. It saves and removes one small file in photo and document storage.

```bash
cd /var/www/dabroker/dabroker/backend/api
sudo -u www-data php artisan production:check
```

`FAIL` must be fixed before launch. `WARNING` should be. It covers production mode, debug mode, HTTPS and the certificate, database and waiting migrations, cache, storage, background jobs, scheduled tasks, email, push notifications, session cookies, allowed websites, log rotation, error alerts, cached configuration, policy pages and test billing.

## Seen from outside on 29 December 2026

Read-only requests to `dabroker-staging.duckdns.org`:

| Check | Result |
|---|---|
| HTTPS; plain HTTP is redirected | Yes |
| Certificate | Let's Encrypt, valid until 5 March 2027. Confirm that it renews by itself |
| `/up` and `/ready` | Working |
| `.env` and `.git` | Refused |
| Debug pages, logs | Not found |
| Admin address without signing in | Refused |
| Request limits; other websites refused | Yes |
| Privacy, terms and deletion pages | Not there yet. They arrive with this update |

Not visible from outside, so still unknown: production mode, workers, backups, log rotation, email delivery and storage settings.

## Settings this update needs

Add to `backend/api/.env`. Keep the file private.

```dotenv
APP_ENV=production
APP_DEBUG=false
LOG_STACK=daily
LOG_LEVEL=warning
SUPPORT_EMAIL=
LEGAL_NAME=
LEGAL_ADDRESS=
# The companies that host the server, store files and send email, in words.
LEGAL_SERVICE_PROVIDERS=
# Set last, after reading the finished pages. Copy the version from config/policies.php.
POLICIES_APPROVED_VERSION=
```

Until the last five are set, the policy pages say that they are being finalised, and nobody is asked to agree to them.

## Update

1. **Back up** the database, the uploaded files and `APP_KEY`. Without `APP_KEY`, saved payout accounts and documents cannot be read.

   ```bash
   cd /var/www/dabroker/dabroker/backend/api
   git rev-parse HEAD   # write this down: it is the version to return to
   mysqldump --single-transaction --routines DATABASE_NAME > ~/dabroker-$(date +%F-%H%M).sql
   sudo tar -czf ~/dabroker-files-$(date +%F-%H%M).tgz storage/app
   ```

   `mysqldump` asks for the login you normally use. Copy both files off the server. If photos are in object storage, back that up there.

2. **Update.**

   ```bash
   php artisan down --retry=60
   git pull --ff-only origin main
   composer install --no-dev --optimize-autoloader --no-interaction
   sudo -u www-data php artisan migrate --force
   php artisan optimize
   sudo systemctl reload php8.3-fpm
   sudo systemctl restart dabroker-queue
   php artisan up
   sudo -u www-data php artisan production:check
   ```

3. **Look** at the policy pages, sign in on a phone, open a photo, and reset a password.

## Go back

The new tables and columns do not disturb the previous version, so return the code and leave the database alone. Do not run `migrate:rollback`: it deletes the records of deletions, blocks and agreements.

```bash
php artisan down
git checkout THE_VERSION_YOU_WROTE_DOWN
composer install --no-dev --optimize-autoloader --no-interaction
php artisan optimize
sudo systemctl reload php8.3-fpm
sudo systemctl restart dabroker-queue
php artisan up
```

Restore the database copy only if data was damaged. Anything saved after the copy is then lost.

## Must be running

| What | How to tell |
|---|---|
| Queue worker (`dabroker-queue`) | `production:check`, "Background jobs". Sends notifications and removes deleted accounts' files |
| Scheduler: `* * * * * php artisan schedule:run` in cron | `production:check`, "Scheduled tasks". Closes auctions, checks payments, erases old reports |
| Daily backup, copied off the server | By hand. No backup job was found in the project |

Try restoring a backup on another computer before launch, and choose how long to keep them. A 30-day limit is a common start; deleted accounts stay in backups until then.

## Errors nobody hears about

There is no error-monitoring service. Attacks alert super admins, but ordinary faults are only written to `storage/logs`. The simplest fix needs no new package: create a Slack webhook, then set `LOG_STACK=daily,slack` and `LOG_SLACK_WEBHOOK_URL`. `SENTRY_LARAVEL_DSN` in `.env.example` does nothing, because Sentry is not installed.

## Phone app

Build only with a chosen address. A release build without one now stops with an error instead of quietly using a developer's address. Signing, building and checking the bundle are in [RELEASE.md](RELEASE.md).

```bash
flutter build appbundle --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://YOUR-DOMAIN/api/v1
```

An APK to share must be built for every phone type, so do not add `--target-platform android-arm` to it. APKs built that way open only on older 32-bit phones.
