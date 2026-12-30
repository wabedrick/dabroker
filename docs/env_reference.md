# Environment Configuration Reference

Use this guide to populate `.env` files (local, staging, production) securely. Never commit real secrets.

## Core Application
| Key | Description | Example |
|-----|-------------|---------|
| `APP_NAME` | Display name for logs/mail | `Broker Backend`
| `APP_ENV` | `local`, `staging`, `production` | `production`
| `APP_DEBUG` | Disable in prod | `false`
| `APP_URL` | Base API URL | `https://api.broker.com`
| `FRONTEND_URL` | Website address, used in the "View conversation" email | `https://broker.com`
| `PUBLIC_PAGES_URL` | Where the policy, support and account deletion pages are read. Empty uses `APP_URL` | `https://broker.com`
| `CORS_ALLOWED_ORIGINS` | Websites on another address that may call the API, separated by commas. Never `*` | `https://broker.com`
| `APP_FORCE_HTTPS` | Force HTTPS redirects when behind load balancer | `true`
| `ASSET_URL` | CDN for media | `https://cdn.broker.com`

## Database & Cache
| Key | Description |
|-----|-------------|
| `DB_CONNECTION` (`mysql`/`pgsql`) with `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` |
| `READ_DATABASE_HOST` | Optional replica for read-heavy queries |
| `CACHE_STORE` | `redis` preferred |
| `QUEUE_CONNECTION` | `redis` or `database` |
| `REDIS_HOST`, `REDIS_PASSWORD`, `REDIS_CACHE_DB`, `REDIS_QUEUE_DB` |

## Authentication & Sessions
| Key | Description |
|-----|-------------|
| `SANCTUM_STATEFUL_DOMAINS` | Allowed first-party domains for SPA/mobile auth |
| `SANCTUM_EXPIRATION` | Token TTL in minutes (set to `null` for non-expiring) |
| `SESSION_DRIVER` (`database`), `SESSION_DOMAIN`, `SESSION_LIFETIME` |
| `APP_KEY` | Generated via `php artisan key:generate` |

## Media & Storage
| Key | Description |
|-----|-------------|
| `FILESYSTEM_DISK` | Default disk (`private`, `s3`, etc.) |
| `MEDIA_DISK` | Disk used by MediaLibrary |
| `LISTING_PHOTO_DISK` | Public property/lodging/room gallery disk; defaults to public when the general media disk is private |
| `MEDIA_LIBRARY_MAX_FILE_SIZE`, `MEDIA_LIBRARY_ALLOWED_MIME` | Upload enforcement |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_BUCKET`, `AWS_DEFAULT_REGION`, `AWS_URL`, `AWS_USE_PATH_STYLE_ENDPOINT` |

## Search & Maps
| Key | Description |
|-----|-------------|
| `SCOUT_DRIVER` (`meilisearch`, `typesense`, `database`) |
| `SCOUT_QUEUE` | `true` to sync via queues |
| `MEILISEARCH_HOST`, `MEILISEARCH_KEY` or Typesense equivalents |
| `MAP_PROVIDER` (`google`, `mapbox`) |
| `MAPS_API_KEY` | Server-side geocoding + map tiles |

## Messaging & Notifications
| Key | Description |
|-----|-------------|
| `OTP_PROVIDER` (`twilio`, `sns`, etc.)
| `OTP_PROVIDER_KEY` / `OTP_PROVIDER_SECRET` / `OTP_SENDER_ID`
| `OTP_TTL`, `OTP_MAX_ATTEMPTS` | OTP expiry (seconds) and retry ceilings |
| `OTP_MAX_SENDS_PER_HOUR`, `OTP_MAX_FAILURES_PER_DAY` | Codes sent (default 5) and wrong guesses (default 20) allowed per address and purpose, from any network |
| `ADMIN_LOGIN_CODE` | Administrators enter an emailed code after their password (default `true`). Set to `false` only while email delivery is broken |
| `ADMIN_TRUSTED_DEVICE_DAYS` | Days an administrator may skip that code on a device they chose to trust (default `7`). `0` removes the choice and ignores devices trusted earlier |
| `MANAGE_READS_PER_MINUTE`, `MANAGE_WRITES_PER_MINUTE` | Host and owner route limits per account (defaults 240 and 120) |
| `OTP_TWILIO_ACCOUNT_SID`, `OTP_TWILIO_AUTH_TOKEN`, `OTP_TWILIO_FROM` or `OTP_TWILIO_MESSAGING_SERVICE_SID` | Required when `OTP_PROVIDER=twilio` |
| `FCM_SERVER_KEY`, `FCM_SENDER_ID` |
| `MAIL_MAILER`, `MAIL_HOST`, `MAIL_PORT`, `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM_ADDRESS`, `MAIL_FROM_NAME` |

## Observability & Security
| Key | Description |
|-----|-------------|
| `SERVER_ERROR_ALERTS` | Tell super admins in the app about unexpected server errors: the kind of error and the line of code, never its message (default `true`) |
| `BACKUP_MARKER` | File that `deploy/backup.sh` touches after a good backup. `production:check` reads its age |
| `LOG_SLACK_WEBHOOK_URL` | Critical alert channel |
| `APP_LOG_LEVEL` | Raise to `warning`/`error` in prod |

## Feature Flags
- Use `config('features.*')` (to be added) mapped to env keys like `FEATURE_BOOKING_REVIEWS=true` for safe rollouts.

## Secrets Handling
- Store values in Azure Key Vault / AWS Secrets Manager.
- Load into runtime via CI/CD or parameter store; never hardcode.
- Rotate OTP/map/storage keys on a schedule and update envs.

Populate `.env`, run `php artisan config:clear && php artisan config:cache`, and verify `php artisan about` to ensure variables surfaced correctly.
## Marketplace rollout configuration

The rollout database flags require no new secrets. The
`MARKETPLACE_OWNER_LIMITS_ENABLED` and
`MARKETPLACE_BOOKING_COMMISSION_ENABLED` environment values default to
false and serve as defaults when no database override applies. Configure
evidence storage and OTP before accepting identity documents. Any future
live checkout integration must require separately approved credentials.

`MARKETPLACE_EVIDENCE_RETENTION_DAYS` controls evidence access and scheduled
deletion from the original submission date (minimum one day). The mobile
verification form displays this server value before submission. Review and
audit records remain after document deletion.

`MARKETPLACE_EVIDENCE_CONSENT_VERSION` defaults to `v1`. Increment it when
publishing changed evidence collection terms, including retention changes.
Clients must submit the current version after an increment; missing or stale
versions receive validation errors. Deploy the mobile disclosure before
changing the version, since older clients need updating to accept new terms.

`MARKETPLACE_DIGITAL_PURCHASES_ENABLED` defaults to false. While it is off, no plan,
trial or promotion can be offered or bought, whatever the rollout flags say, and the
app and website hide them. Keep it off until Google Play Billing is built.

`MARKETPLACE_SANDBOX_BILLING` defaults to false. Only local/testing environments
can enable the synthetic subscription and promotion checkout flow. Set a random
`MARKETPLACE_MOCK_WEBHOOK_SECRET` of at least 32 characters locally to test signed
callbacks; never commit it. Country purchase flags also apply. Neither setting
enables live collection. See [the billing guide](phase2_billing_guide.md) for
commands, signature format, migrations and remaining provider work.

`FLUTTERWAVE_SECRET_KEY` and `FLUTTERWAVE_WEBHOOK_HASH` enable online payment for
stays. A live key is refused unless `FLUTTERWAVE_LIVE_ENABLED=true`. See
[booking_payments.md](booking_payments.md). A test key is ignored when
`APP_ENV=production`. `BOOKING_TIMEZONE` (default
`Africa/Kampala`) is the local time used for check-in and refund deadlines.

## Policies and account deletion

| Key | Description |
|-----|-------------|
| `SUPPORT_EMAIL` | Address shown on the public pages. Required before the policies are published. Use a mailbox someone reads |
| `LEGAL_SERVICE_PROVIDERS` | The companies that host the server, store files and send email. Required before the policies are published |
| `LEGAL_NAME`, `LEGAL_ADDRESS` | The operator. The name defaults to the one in `config/policies.php`; the address is optional |
| `POLICIES_APPROVED_VERSION` | Set to `version` in `config/policies.php` after reading the finished pages. Until then they show as being finalised and nobody is asked to agree |
| `POLICIES_ENFORCE` | Refuse posting until the current published terms are accepted (default `true`) |
| `FINANCIAL_RETENTION_YEARS` | How long the pages say payment records are kept (default 5) |
| `CLOSED_REPORT_RETENTION_DAYS` | When quoted content in closed reports is erased (default 365) |

See [google-play/RETENTION.md](google-play/RETENTION.md). The daily `privacy:maintain` command and a queue worker must be running.
