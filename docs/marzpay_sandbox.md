# MarzPay sandbox evaluation

This prepares the Laravel subscription integration for **isolated development testing**. MarzPay has not been contacted with real credentials and no business account test has passed yet. Automated tests simulate documented provider responses using Laravel HTTP fakes. No live collection, payout, refund API or automatic renewal has been enabled. Released mobile apps have no new checkout button.

## Before connecting an account

MarzPay's [sandbox guide](https://wallet.wearemarz.com/documentation/start-here/sandbox-mode/) states that sandbox and live use the **same API URL**, with the business account setting selecting the mode. An application flag cannot force a live MarzPay business into sandbox. Checking the response after a collection cannot undo a live charge. Use a dedicated sandbox business and confirm its mode in MarzPay before enabling outbound requests; never use live business credentials for this evaluation.

The adapter requires `APP_ENV=local` or `testing`, the existing development billing flag, both MarzPay sandbox flags, credentials, a webhook signing secret and an HTTPS callback. All flags default to false. It rejects live-mode responses. Do not change the customer-facing Droplet's `APP_ENV` or enable these settings there. Use a separate local development backend with an HTTPS callback address reachable by MarzPay.

## Account and local configuration

1. Create a business account at [MarzPay](https://wallet.wearemarz.com/), verify your email and complete the onboarding information requested. Keep the business in Sandbox Mode.
2. Generate an API key and secret in the dashboard. Enable the Uganda collection services required by the account. Follow the [quickstart](https://wallet.wearemarz.com/documentation/start-here/getting-started/).
3. Register the isolated backend's HTTPS URL ending in `/api/v1/marketplace/webhooks/marzpay-sandbox`. Enable outgoing webhook signatures, select collection completion/failure/cancellation events, and copy the signing secret. See [webhooks](https://wallet.wearemarz.com/documentation/platform/webhooks/).
4. Store the credentials only in the isolated backend's untracked `.env` or approved secret store. Never send them in chat or put them in Flutter.

```dotenv
MARKETPLACE_SANDBOX_BILLING=true
MARZPAY_SANDBOX_ENABLED=true
# Set true only after checking the actual MarzPay BUSINESS setting.
MARZPAY_SANDBOX_ACCOUNT_CONFIRMED=true
MARZPAY_API_KEY=
MARZPAY_API_SECRET=
MARZPAY_WEBHOOK_SECRET=
MARZPAY_CALLBACK_URL=https://YOUR-ISOLATED-BACKEND/api/v1/marketplace/webhooks/marzpay-sandbox
```

5. In that development backend, run `php artisan migrate` to add the checkout tracking table, then `php artisan config:clear`. No existing table or property is reset. The new migration is `2026_12_10_000002_create_marzpay_sandbox_checkouts.php`.
6. Ensure the local Uganda catalogue exists (`php artisan db:seed --class=UgandaMarketplaceSeeder` if needed). Enable Uganda's **subscription purchases** flag in the isolated admin rollout screen. Listing enforcement, promotions and production purchases can remain off. Authenticate a verified test account using the existing login flow.

## Test API

All paths below start with `/api/v1`. Checkout and verification require the test account's Sanctum bearer token and are limited to 10 requests per minute. Prices and terms come from Laravel, never the client.

**POST `/marketplace/marzpay-sandbox/subscription-checkouts`**

```json
{
  "country": "UG",
  "plan": "owner-plus",
  "interval": "monthly",
  "phone_number": "+256712345678",
  "idempotency_key": "123e4567-e89b-42d3-a456-426614174000"
}
```

Use one new UUID for each distinct purchase and keep it for retries. Optional `organization` is an authorized organization UUID, subject to the existing representative/verification rules. Only UGX 500–10,000,000 is supported by this evaluation. Annual checkout requires a configured annual price.

The response returns `data.public_id`, `status`, `request_state`, `merchant_reference`, `transaction_uuid`, `amount_minor`, `currency` and `sandbox: true`. The provider gets a separately stored UUID v4 merchant reference. A completed-looking initiation response alone grants no access.

**POST `/marketplace/marzpay-sandbox/payments/{public_id}/verify`**, with `{}` as the body, independently queries MarzPay using the stored transaction UUID. The adapter checks the UUID, merchant reference, gross amount, currency and explicit sandbox mode. `completed` and the documented completed simulation status `sandbox` can activate only after this independent read; `pending` and `processing` grant no access. Failed and cancelled outcomes close the pending subscription. Repeated verification does not extend the purchased dates.

**POST `/marketplace/webhooks/marzpay-sandbox`** is public but requires the configured HMAC signature over the timestamp and exact request body, with a five-minute timestamp tolerance. The handler validates the collection event, independently reads the transaction, and records each normalized outcome once. It never trusts a client-submitted paid status. No API credentials, raw payment phone or raw provider error is returned to the app. Only a keyed phone fingerprint is stored for retry consistency.

## Ambiguous responses and unsupported operations

- A collection POST is claimed in the database before HTTP and is never automatically sent twice. Timeouts, process crashes and uncertain errors remain unresolved instead of being retried with a new collection.
- Retry the original checkout with the **same key** to recover the local payment ID and merchant reference. If the transaction UUID is unknown, await a signed callback or find the matching merchant reference in MarzPay's dashboard. Supply its `transaction_uuid` to the verification endpoint; the backend independently checks it before binding it. Do not create a replacement payment or reset request state to `prepared`.
- While a MarzPay payment is pending, cancellation and replacement checkout are blocked until reconciliation. Payment receipts advertise no provider cancellation action. Cancelling already granted subscription access still preserves its paid period.
- MarzPay records are labelled as development tests in billing history and receipts. Mock refund controls cannot refund them. The provider documents dashboard-managed refunds, not a merchant refund API; no fake refund is issued by this adapter.
- Collection/status response shapes, callback delivery, real credentials and account service activation still require a controlled test against the actual MarzPay sandbox. Unexpected responses fail without granting access. This is not proof of settlement reliability or readiness for live payments.

## Validation

Run `php vendor/bin/phpunit --filter MarzPaySandboxTest` and the existing subscription billing tests, with PHP GD enabled for the full suite. Tests prevent stray HTTP requests and cover server prices, retry consistency, reference binding, callback replay, signed/stale events, amount/currency/mode mismatches, pending outcomes, timeout recovery, callback-before-response ordering, organization ownership and production guards.

Flutter checks: `flutter test test/features/marketplace/billing_history_test.dart test/features/marketplace/subscriptions_test.dart`.

Validation for this increment: 277 backend tests passed and 1 MySQL-only test was skipped (1837 assertions), including 28 MarzPay cases. All 7 affected Flutter tests passed. Analysis of the changed Dart files reported only existing SDK Material import deprecations. MySQL concurrency and actual MarzPay sandbox credentials/callback delivery have not been verified.

Before any live launch, separately complete provider account verification and settlement/refund checks, confirm payment/app-store requirements for the actual owner-plan benefits, and obtain approval to enable live collection. Nothing in this increment enables that path.
