# Phase 2 billing development guide

Updated 5 December 2026. Phase 2 is **in progress**. This implementation supports
development payments only; it is not a live payment or app-store billing integration.

## Implemented behavior

Owner-plan offers now support scheduled percentage discounts through
`terms.discount_basis_points` (0–9900), `discount_starts_at` and `discount_ends_at`.
The start is inclusive and the end exclusive. Both dates must be supplied together.
Admin catalogue controls edit these values; existing offer audit logs record changes.
`effective_price_minor` and `effective_annual_price_minor` expose current prices.
Checkout independently calculates the price and snapshots it; subsequent expiry
or edits do not alter existing payment amounts. Discount amounts round down to
whole minor units. Clearing both dates disables the discount. This supports
scheduled public discounts, not coupon codes or per-customer redemption limits.

- Personal and verified organization subscription checkout uses configured monthly
  or annual prices. Missing annual prices cannot be purchased. Prices, plan terms,
  billing dates and organization scope are snapshotted by Laravel.
- Pending, failed and cancelled payments grant no entitlements. A verified mock
  provider result activates a pending subscription once. Future renewals and plan
  changes start at the current term end, without overlapping paid periods or
  prorated charges. Upgrades currently follow this same scheduled-change rule.
- Trials never charge or renew automatically. Cancellation preserves already
  granted access; pending checkout cancellation closes its pending subscription.
- Grace periods are snapshotted. Expiration preserves properties. Owners can choose
  which approved listings stay available under their current allowance; selection
  cannot include another account's properties. Existing listings are not silently
  unpublished when monetization is enabled or a subscription expires.
- Organization subscriptions do not grant personal entitlements. Staff limits
  apply to new memberships for organizations enrolled in an enforced subscription
  market; existing staff are preserved. Membership still requires independent
  authorization review before employees may publish.
- Included boosts reserve monthly allowances; organization allowances are shared.
  Paid package checkout uses database prices and immutable placement/duration terms.
  Scheduled benefits activate only after verification and expire by timestamp.
- Sponsored search positions retain filters and organic results. Featured/homepage
  sections return at most three eligible properties, retaining the same filters.
  Flutter and web label paid placements. Delivery impressions, views and enquiries
  are aggregate activity counts, not unique users or proven advertising conversions.
- Billing history and development receipts are private. Granular administrators
  can inspect payments and issue bounded, idempotent partial/full mock refunds.
  Full refunds remove paid entitlements; financial and property records remain.
  A refunded promotion is labelled refunded and no longer blocks a new reservation.
- Flutter supports package browsing, test checkout, history, receipts, cancellation,
  scheduled promotions, organization selection and retained-listing selection.
  Retry keys are stable and submission controls prevent duplicate taps.
- The web admin billing page provides paginated transaction review and development
  refunds. Viewing records and changing financial state create audit records.

## Configuration and migrations

No additional runtime dependency or paid infrastructure was added. Apply additive
migrations using the established backed-up development/staging process; do not use
`migrate:fresh` or reset an existing database. New migrations in this increment:

- `2026_12_04_000003_extend_marketplace_billing.php`: organization/interval/reminder
  subscription fields; nullable booking references for digital payments; payment
  purpose/snapshot/refund totals; webhook event ledger and immutable refund rows.
- `2026_12_05_000001_add_promotion_payment_links.php`: property checkout references
  and unique payment-to-promotion links; subscription links become optional for
  separately purchased promotions.

They build on the earlier subscription and listing-promotion migrations. No migration
was run on the owner's application database in this increment. SQLite migration
coverage does not establish MySQL migration/concurrency compatibility.

Development configuration:

```dotenv
APP_ENV=local
MARKETPLACE_SANDBOX_BILLING=false
MARKETPLACE_MOCK_WEBHOOK_SECRET=
```

Keep sandbox billing false by default. In an isolated development environment only,
set it true and configure a random local webhook secret of at least 32 characters.
Never commit the secret. Production rejects this mock path even if the flag is true.
Enable `subscription_purchases` and/or `paid_property_promotions` for the chosen
country through the existing admin rollout controls for individual development tests.
Flutter exposes test checkout only in debug mode and when the server permits it.
Do not enable live collection by changing these flags.

Run the existing permission seeder through the normal environment setup to register
`marketplace.manage_billing`; assign it only to authorized financial reviewers.
Refunding one's own purchase is forbidden. Existing permissions continue to protect
pricing, rollout flags and entitlements independently.

Run Laravel's scheduler. `marketplace:expire-subscriptions` executes hourly;
`marketplace:subscription-reminders` executes daily and sends an in-app reminder
once within three days of term end. Neither command charges customers.

## API contracts

All paths below have prefix `/api/v1`. Except the signed webhook and public promoted
listing endpoint, they require Sanctum authentication. UUIDs identify public records.
Checkout returns `{data: {public_id, purpose, amount_minor, currency,
currency_decimals, status, refunded_minor, sandbox, receipt, purchase, refunds}}`.
`receipt` is null until paid. Development records are explicitly not tax invoices.

| Method and path | Request / behavior |
| --- | --- |
| POST `/marketplace/subscription-checkouts` | `country`, `plan`, `interval` (`monthly`/`annual`), optional `organization`, UUID `idempotency_key`; pending intent, 201 or replay 200 |
| GET `/marketplace/payments` | Paginated own history, optional `page` |
| GET `/marketplace/payments/{uuid}` | Own payment detail and safe refund summaries |
| POST `/marketplace/payments/{uuid}/cancel` | Close own pending mock checkout; replay is harmless |
| GET `/marketplace/subscriptions/listing-selection` | `country`, optional `organization`; current limit and approved scoped listings |
| PUT `/marketplace/subscriptions/listing-selection` | Same scope plus `properties` UUID array; retain selections, pause other approved listings without deletion |
| GET `/marketplace/properties/{uuid}/promotion-catalog` | Assigned manager's current country, active packages and sandbox availability |
| POST `/marketplace/properties/{uuid}/promotion-checkouts` | `package`, UUID `idempotency_key`, optional ISO `starts_at` within 90 days |
| POST `/marketplace/properties/{uuid}/included-boost` | UUID `idempotency_key`, optional ISO `starts_at` within current allowance month and paid period |
| GET `/marketplace/promotions` | Own paginated history; optional property UUID |
| GET `/properties/promoted` | `placement=featured` or `homepage`; same location/category/price filters as browse |
| GET `/admin/marketplace/payments` | Requires `marketplace.manage_billing`; optional status and page |
| POST `/admin/marketplace/payments/{uuid}/refunds` | Same permission; UUID `idempotency_key`, positive integer `amount_minor`, `reason` |
| POST `/marketplace/webhooks/mock` | Development-only signed provider event described below |

Client prices and payment status never authorize purchases. Reusing a checkout or
refund key for a different request yields 409. Wrong ownership yields 403/404.
Unavailable rollout/sandbox yields 409; invalid request/amount yields 422.
All money is integer minor units, rendered using the server's currency precision.

## Development payment verification

For a local synthetic checkout only, an operator can run:

```sh
php artisan marketplace:mock-payment PAYMENT_UUID paid
```

The command also accepts `pending`, `failed` and `cancelled`. It reads the reference,
currency and amount from the backend and passes a synthetic result through the
verification service. No real money moves. It must never represent an actual payment.

To exercise webhook authentication instead, send a JSON object containing
`event_id`, `payment` UUID, `reference`, `currency`, integer `amount_minor` and
`status` (pending/paid/failed/cancelled). Set `X-Marketplace-Timestamp` to Unix seconds
and `X-Marketplace-Signature` to the hexadecimal HMAC-SHA256 of
`timestamp + "." + exact_raw_request_body`, keyed with the local webhook secret.
Timestamps must be within five minutes. No secret or raw webhook payload is logged.
Identical event replay is accepted once; conflicting payload replay is rejected.
Successful/refunded payments cannot be downgraded by late callbacks, and closed
digital checkouts cannot activate from late paid events.

Production adapters must independently verify provider events/transactions and
implement actual refunds. The mock controller/CLI is not that adapter.

## Validation and remaining work

Latest full baseline: 130 backend tests passed, 857 assertions; one MySQL-only
concurrency test skipped. Two additional billing tests passed in the focused
8-test run (108 assertions). All 24 Flutter tests passed. Web: nine tests and
production build passed. Flutter analysis reported 77 informational notices on
the installed SDK; the default command returned 1 because infos are fatal by
default. The final post-fix results are recorded in the implementation roadmap.

Remaining Phase 2 work includes real store billing and backend purchase verification,
store sandbox product testing, provider selection/credentials, real refund adapters,
production tax invoice configuration, immediate prorated upgrades if desired,
promotional discount lifecycle, complete entitlement-driven dashboards, and MySQL
migration/parallel-request validation. Browser interaction has not been verified:
the browser integration previously failed during bootstrap. These are not passed
checks and Phase 2 must not be described as complete.

Google Play/Apple digital subscriptions and boosts require a store-compliant flow;
do not substitute a mobile-money link in a released mobile app. Accommodation and
other real-world services have a separate billing classification. Policies must
be rechecked before release: [Google payments policy](https://support.google.com/googleplay/android-developer/answer/9858738?hl=en)
and [Apple review guidelines](https://developer.apple.com/app-store/review/guidelines/).
Provider availability, professional commission rules, tax documents and settlement
arrangements require country-specific review; this guide makes no legal guarantee.

Owner input needed for external verification: the existing Linux/MySQL test runner
location, store developer/sandbox product setup and approved credential locations.
Do not paste secrets into chat. Production deployment/live collection require
separate explicit approval. No commits or pushes were made in this increment.
