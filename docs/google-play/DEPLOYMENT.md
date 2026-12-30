# Servers: staging, production, updates and rollback

For the person who runs the server. **These steps have not been run on a live server as written.** The production files were tried on a Windows computer with Nginx, PHP and a self-signed certificate. The staging paths and service names come from earlier project documents, so check them first.

| | Staging, today | Production, new |
|---|---|---|
| Website | `dabroker-staging.duckdns.org` | `dabroker.app`; `www` leads to it |
| API | the same address, `/api/v1` | `api.dabroker.app/api/v1` |
| Policy, support and deletion pages | the same address | `dabroker.app` |
| Folder | `/var/www/dabroker/dabroker` | `/var/www/dabroker-production` |
| Database, files, `.env`, `APP_KEY` | its own | its own, never copied from staging |
| Queue service | `dabroker-queue` | `dabroker-production-queue` |

Both can share one server: the new Nginx files answer only for the new names.

**State on 30 December 2026, evening.** Production was set up that day in its own folder, with its own database and settings. `https://api.dabroker.app/ready` answers, and payments and paid plans are off. Its Nginx file, `/etc/nginx/sites-available/dabroker-production`, was not made with step 4 below. One part is missing from it: `dabroker.app/privacy-policy` and the other public pages show the website instead of the policy, support and deletion pages. They do open on `api.dabroker.app`. Do not repeat the steps below on that server; use them to compare. **Never run `key:generate` there again.**

# Set up production

Do this once. Each step needs the owner's approval, because it changes a public server.

## 1. DNS

At the company where the domain was bought, add:

| Type | Name | Value |
|---|---|---|
| A | `@` | the server's IPv4 address |
| A | `www` | the same |
| A | `api` | the same |

Add matching `AAAA` records only if the server has a working IPv6 address. The email provider gives its own records (SPF, DKIM, DMARC); without them, codes may land in spam. Changes can take some hours. Check with `dig +short api.dabroker.app`.

## 2. Code, database and settings

```bash
sudo git clone https://github.com/wabedrick/dabroker.git /var/www/dabroker-production
cd /var/www/dabroker-production/backend/api
sudo cp ../../deploy/production/env.example .env
sudo chown -R www-data:www-data storage bootstrap/cache .env && sudo chmod 600 .env
composer install --no-dev --optimize-autoloader --no-interaction
```

Create an empty MySQL database and a user that can reach only that database. Fill in `.env`; every line is explained there. Then:

```bash
sudo -u www-data php artisan key:generate
sudo -u www-data php artisan migrate --force
sudo -u www-data php artisan db:seed --class=BasePermissionsSeeder --force
sudo -u www-data php artisan storage:link
php artisan optimize
```

`key:generate` is for the first setup only. Running it again makes saved payout accounts and documents unreadable. If `storage:link` is refused, run it once as the owner of `public`.

## 3. Website

```bash
cd /var/www/dabroker-production/web_app
npm ci
VITE_API_ORIGIN=https://api.dabroker.app npm run build
```

## 4. Nginx and HTTPS

```bash
cd /var/www/dabroker-production
mkdir -p ~/nginx && deploy/production/render-nginx.sh dabroker.app ~/nginx
sudo mkdir -p /var/www/letsencrypt
sudo cp ~/nginx/dabroker-production-http.conf /etc/nginx/conf.d/
sudo nginx -t && sudo systemctl reload nginx

sudo certbot certonly --webroot -w /var/www/letsencrypt --deploy-hook "systemctl reload nginx" \
  -d dabroker.app -d www.dabroker.app -d api.dabroker.app

sudo cp ~/nginx/dabroker-production-https.conf /etc/nginx/conf.d/
sudo nginx -t && sudo systemctl reload nginx
sudo certbot renew --dry-run
```

The last line proves that the certificate will renew by itself. If PHP is not 8.3, put `PHP_SOCKET=/run/php/phpX.Y-fpm.sock` in front of `render-nginx.sh`. Stop if `nginx -t` reports an error: the running sites are not affected until the reload.

## 5. Background work and backups

```bash
sudo cp deploy/production/dabroker-production-queue.service /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now dabroker-production-queue
sudo cp deploy/production/dabroker-production.cron /etc/cron.d/dabroker-production
```

The cron file also runs `deploy/backup.sh` every night. Its settings go in `/etc/dabroker-backup.conf`, and are listed at the top of the script. One encrypted file holds the database, uploaded files and `.env`. Each copy is opened again to check it, and copies older than 30 days are removed after a good run.

- **Set `UPLOAD_COMMAND`**, so that copies leave the server. Otherwise losing the server loses both.
- **Keep the passphrase somewhere else too.** Without it the backups cannot be opened.
- **Prove it once** before launch: `deploy/restore-test.sh FILE NAME_restore_test LOGIN_FILE` loads a backup into an empty test database and counts what came back.

## 6. Check and publish

```bash
cd /var/www/dabroker-production/backend/api
sudo -u www-data php artisan production:check
```

The owner approved policy version `2026-12-30`, and `POLICIES_APPROVED_VERSION` in the settings file says so. The pages open to the public once `SUPPORT_EMAIL` and `LEGAL_SERVICE_PROVIDERS` are filled in. Read them on the website then, because those two details were not in the text that was approved.

For the first administrator, register in the app, confirm the email address, then give that account the role:

```bash
sudo -u www-data php artisan tinker --execute='App\Models\User::where("email", "ADDRESS")->firstOrFail()->assignRole(Spatie\Permission\Models\Role::where("name", "super_admin")->get());'
```

Never run the demo seeders here. Their passwords are in the public code; production refuses them, and `production:check` looks for their accounts.

## Links that follow the domain

| What | Setting |
|---|---|
| Policy, support and deletion links | `PUBLIC_PAGES_URL` on the server, `WEB_BASE_URL` in the app |
| "View conversation" in emails | `FRONTEND_URL` |
| Which website may call the API | `CORS_ALLOWED_ORIGINS`, `SANCTUM_STATEFUL_DOMAINS`, `SESSION_DOMAIN` |
| Password reset and email confirmation | Nothing to set. Both send a code to type in, not a link |

# Running it

## Check the server

After updating, run this on the server. It never prints a secret. It saves and removes one small file in photo and document storage.

```bash
cd /var/www/dabroker-production/backend/api   # staging: /var/www/dabroker/dabroker/backend/api
sudo -u www-data php artisan production:check
```

`FAIL` must be fixed before launch. `WARNING` should be. It covers production mode, debug mode, HTTPS and the certificate, database and waiting migrations, cache, storage, background jobs, scheduled tasks, email, push notifications, session cookies, allowed websites, log rotation, error alerts, cached configuration, policy pages, website and API addresses, age of the last backup, online payments, plans and test billing.

## Staging, seen from outside on 29 December 2026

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

## Update

These are staging's paths. For production use its folder and `dabroker-production-queue`, and `deploy/backup.sh` for step 1.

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

   Staging's website is built without `VITE_API_ORIGIN`, as before.

3. **Look** at the policy pages, sign in on a phone, open a photo, and reset a password.

Staging needs no new settings for this update. Its Flutterwave test key keeps working only while its `APP_ENV` is not `production`; with `production`, a test key is ignored. To show plans and promotions there for testing, set `MARKETPLACE_DIGITAL_PURCHASES_ENABLED=true`.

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
| Queue worker | `production:check`, "Background jobs". Sends notifications and removes deleted accounts' files |
| Scheduler, in cron | `production:check`, "Scheduled tasks". Closes auctions, checks payments, erases old reports |
| Nightly backup, copied off the server | `production:check`, "Backups", fails when the last good one is over 26 hours old |

## Hearing about errors

- **Unexpected server errors** alert super admins inside DaBroker: the kind of error and the line of code, never its message or anyone's data. The same fault alerts once an hour, and there are at most five alerts an hour. Details are in `storage/logs`.
- **A server that is down cannot alert anyone.** Use any outside uptime service to open `https://api.dabroker.app/ready` every few minutes and email the owner. Choosing one is still to do.
- Slack also works: `LOG_STACK=daily,slack` and `LOG_SLACK_WEBHOOK_URL`.

## Deleting an account for someone

When someone who cannot sign in asks support to delete their account, first confirm that the request comes from its email address. Then:

```bash
sudo -u www-data php artisan account:erase ACCOUNT_NUMBER --email=THEIR_ADDRESS
```

It follows the same rules as the button in the app, asks before erasing, and cannot be undone. "Delete" in the staff pages only suspends and hides an account.

## Phone app

Signing, building and checking are in [RELEASE.md](RELEASE.md). An APK to share must be built for every phone type, so do not add `--target-platform android-arm` to it. APKs built that way open only on older 32-bit phones.
