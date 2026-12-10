# Implementation Roadmap

The roadmap is organized into milestone waves spanning ~2-week sprints. Each milestone lists key deliverables, dependencies, and exit criteria to keep both Flutter and Laravel workstreams aligned.

## Sprint 0 – Environment & Foundations
- **Deliverables**
  - Repository setup finalized with trunk-based + short-lived feature branches; pre-commit hooks enforcing format/lint/security scans.
  - CI/CD skeletons for Flutter (GitHub Actions + Codemagic) and Laravel (GitHub Actions + Forge/Envoy) running analyze/test on every PR.
  - Base Flutter app (navigation shell, design tokens, localization scaffolding, secure networking configuration) committed.
  - Base Laravel app (Sanctum/JWT auth, health endpoint, request validation middleware, logging stack) committed.
  - Secrets management story defined (environment variable templates + secret manager wiring for dev/staging/prod).
  - Observability stack provisioned (Sentry/Crashlytics projects, Log aggregation destination, Metrics dashboards skeleton).
- **Task Breakdown**
  - _DevOps Lead_: configure GitHub Actions workflows, Dependabot, CodeQL, Android/iOS build pipelines, Docker-based local dev containers.
  - _Flutter Lead_: run `flutter create`, integrate riverpod/go_router/dio, set up flavors (dev/staging/prod), add base theme from `docs/ui_design_system.md`.
  - _Backend Lead_: run `laravel new`, install Sanctum + Spatie Permission, configure Sail or Herd, add health + readiness endpoints, set up Pint/PhpStan.
  - _Security Lead_: define threat model checklist, integrate secret scanning (GitGuardian/trufflehog), configure WAF/rate limiting defaults.
  - _Product/Design_: finalize color/typography tokens in Figma, export Style Dictionary bundle for Flutter consumption.
- **Dependencies**: finalize map provider, OTP provider, storage provider, and hosting region selections.
- **Exit Criteria**: automated tests + linters green on CI; dev/staging environments accessible; critical decision log entries closed with owners.

## Sprint 1 – Identity, Admin, Compatibility (REQ-001, REQ-010, REQ-012, REQ-015)
- **Flutter**: registration/login screens, OTP flow, profile shell, role-aware routing guards.
- **Laravel**: auth APIs, role/permission matrix, admin panel scaffold with user verification.
- **Security**: HTTPS-only configs, input sanitization, file upload policies.
- **Exit Criteria**: users can register/login via mobile; admins can verify accounts; compatibility matrix documented.

## Sprint 2 – Real Estate Core (REQ-002, REQ-003, REQ-004, REQ-005, REQ-013)
- **Flutter**: property search UI (filters, map, cards), property detail view, favorites/share actions, professional directory UI.
- **Laravel**: property CRUD with approval workflow, professional directory endpoints, messaging hooks for inquiries.
- **UX**: responsive layouts and accessibility pass.
- **Exit Criteria**: Approved properties visible/searchable, interactions recorded, consultation requests reach professionals.

## Sprint 3 – Lodging Platform (REQ-006, REQ-007, REQ-017 subset)
- **Flutter**: lodging search (GPS auto locate, amenities filters, map layer), lodging detail page with policies/media, host onboarding forms.
- **Laravel**: lodging models, amenities taxonomy, availability calendar service, media ingestion pipeline, map geocoding service.
- **Exit Criteria**: Hosts can submit facilities for approval with full metadata; guests can discover lodgings via map/text search.

## Sprint 4 – Booking & Communication (REQ-008, REQ-009)
- **Flutter**: booking wizard, confirmation flows, booking management list, in-app chat threads, push notification handling.
- **Laravel**: booking engine (availability validation, cancellation rules), messaging service (WebSocket/Pusher), notification fan-out (Firebase + email).
- **Quality**: widget tests for booking logic, API feature tests for booking/messaging.
- **Exit Criteria**: Users book/cancel stays, chat in real time, receive notifications across channels.

## Sprint 5 – Hardening & Non-Functional (REQ-011, REQ-014, REQ-016, REQ-017 remainder)
- **Performance**: load tests hitting 10k concurrent, caching strategies (Redis, HTTP caching), pagination/perf instrumentation.
- **Reliability**: backup automations, disaster recovery drill, monitoring dashboards, error alerting.
- **Maintainability**: log aggregation, analytics funnel instrumentation, documentation refresh.
- **Exit Criteria**: SLAs validated, backup restore test passed, observability dashboards live, release readiness checklist green.

## Backlog / Future Enhancements (REQ-018)
- **In-app payments**: premium listings, booking deposits; integrate Stripe/Paystack depending on region.
- **Virtual tours**: video hosting, 3D asset streaming.
- **AI recommendations**: property similarity engine leveraging user activity.
- **Advanced admin permissions**: granular RBAC, audit exports.

## Cross-Cutting Workstreams
- **QA Automation**: expand from Sprint 2 onward (Flutter integration tests, Laravel Dusk for admin panel, Postman/Prism contract tests).
- **Design System**: maintain shared components library to keep mobile consistent.
- **Localization Prep**: externalize strings and follow i18n best practices even before multiple languages ship.

## Risk & Mitigation Tracker
| Risk | Impact | Mitigation |
|------|--------|------------|
| Provider delays for OTP/maps | Blocks onboarding + search maps | Secure contracts in Sprint 0, keep abstraction layer to switch providers |
| Media storage costs spike | Budget overrun | Add lifecycle rules, compress media, limit upload sizes |
| Booking concurrency issues | Double-booked lodgings | Use DB transactions + pessimistic locking on availability slots |
| Messaging latency | Poor UX | Evaluate managed Pusher/Ably vs self-hosted WebSockets; include performance SLOs |

Keep this roadmap updated at each sprint review, adjusting scope as dependencies close or new constraints emerge.
# Owner-to-customer marketplace rollout

## Business model

DaBroker connects buyers and tenants to property owners, guests to hosts,
and customers to qualified professionals. Account registration, search,
ordinary viewing requests, direct contact, reporting, and basic verification
remain free. Ownership review is independent of payment.

Flutter offers WhatsApp contact when the listing supplies a usable international
number. Seekers can use the owner conversation when a listing has no such number.
An ordinary viewing starts as a request for the owner to confirm. The
administrator dashboard counts distinct accounts holding a historical broker,
traditional broker or agent role using the same criteria as the transition audit.

Revenue comes from optional marketing and promotions, owner software,
completed accommodation bookings, approved professional services, and
clearly labelled advertising. Each market controls its own prices and
currency. DaBroker will use approved third-party settlement arrangements
for real-world payments, with independent approval for any proposed
custody or rent collection.

## Phase 1 operator workflow

After applying additive migrations, provision the Uganda catalogue with
`php artisan db:seed --class=UgandaMarketplaceSeeder` and grant the new
permissions through the existing `BasePermissionsSeeder` release step.
Open **Admin → Marketplace Rollout**. Rollout administrators can choose
global settings or a country and set each feature to on, off or inherit.
For active markets, country overrides take precedence over global values
and repository defaults. Checkout remains unavailable even when a rollout
flag is on. The booking commission flag controls quote snapshots only.

During free growth, keep Subscription enforcement off, or turn it on for
a pilot market and grant an owner or organization a time-bounded higher
limit. The largest active grant wins and overlapping grants do not stack.
When a grant expires or is revoked, the base plan applies to subsequent
activations. Existing active listings stay published. Current grants cover
listing capacity. Paid entitlements, renewal, upgrade and downgrade
transitions belong to Phase 2.

Audit entries for flags and allowances are in the existing moderation log.
Dedicated permissions allow separate control of rollout and grants. Only
existing catalogue administrators should manage country activation.

For development verification, run `php artisan test --filter Marketplace`
from `backend/api`, then the full Laravel suite against the test database.
From `mobile_app/broker_app`, run `flutter analyze` and `flutter test`.
Build the admin frontend using `npm run build` from `web_app`.

## Financial reporting design for later phases

Reconciled records will report gross transaction value, actual platform
revenue, refunds, and outstanding provider obligations separately. Revenue
by country and business category should preserve the original currency.
The reporting layer must use booking and payment snapshots, earned
commission events, refund reversals, and settlement records. Future CSV
exports require a dedicated financial reporting permission and an audit
record. Phase 1 flags and allowances do not post financial transactions.

1. **Foundation and trust.** Reuse existing moderation, OTP, inquiries and
   account roles. Stage evidence review, organization authorization, the
   publication gate, country pricing, and rollout controls. Use
   `php artisan marketplace:audit-legacy-brokers` to identify accounts for
   manual review while preserving their records and approved listings.
   Validate migrations and private storage in MySQL staging.
2. **Core monetization.** Add the subscription lifecycle, grace periods,
   listing selection, boosts and billing management. Extend the existing
   provider-independent intent service with digital billing, independently
   verified receipts, authenticated notifications and replay handling.
   Test every entitlement state before enabling purchase entry points.
3. **Accommodation monetization.** Exercise availability and commission
   snapshots alongside an approved physical-services payment provider.
   Add cancellation and refund state, earned commission events, settlement
   reconciliation, and audited finance reports and exports.
4. **Property management.** Add rental units, tenants, lease records, rent
   tracking, maintenance and reminders. Test landlord and tenant isolation.
   Keep in-app rent collection behind its own provider and compliance gate.
5. **Additional revenue streams.** Add verified professional profiles,
   service bookings, optional inspection, corporate advertising and
   international expansion. A prior migration retired the professional
   tables, so use additive migrations and assess historical recovery.
   Build consolidated revenue analytics on reconciled records and review
   professional fee sharing separately in each market.

## Payment and store assessment

- Flutterwave documents collections from Ugandan mobile money users.
  Confirm marketplace settlement, onboarding, refund and reconciliation
  capabilities with the intended merchant account before selection.
  [Uganda mobile money](https://developer.flutterwave.com/api/charge/uganda-mobile-money)
  [Flutterwave webhooks](https://developer.flutterwave.com/docs/webhooks)
- Pesapal API 3.0 documents merchant references and server-side verification
  after redirects and notifications. Confirm the actual account's country,
  networks, refunds and settlement scope in its sandbox before integration.
  [Pesapal transaction verification](https://developer.pesapal.com/how-to-integrate/e-commerce/api-30-json/gettransactionstatus)
- Plan for platform billing and server-side purchase verification for
  mobile digital subscriptions and boosts. Apple explicitly discusses
  paid boosts shown in the same app. Accommodation and other physical
  services delivered off app use a separate checkout path. Recheck both
  policies for the published storefront and approved exceptions.
  [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
  [Google Play Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738)

## Verification deployment

Use a shared private storage disk across API replicas and scheduler. The
default `private` disk is suitable for local work. Production needs shared
storage and retained Laravel encryption keys for existing evidence. Configure
a real OTP and email provider, schedule evidence maintenance, and rehearse
review access and retention in staging. Publish evidence collection and
retention terms before accepting real identity documents. Ownership evidence
approval includes a location check and does not constitute a physical
inspection or a guarantee of legal title.

## Phase 1 development checkpoint, 3 December 2026

The verification queue now flags matching lodging addresses as well as
property addresses for reviewer investigation. Employees need current
authorization to submit listing evidence or create an organization auction.
Pausing a property hides the auction from public requests, blocks bids and
prevents scheduled activation. The existing employee assignment model
still limits management to the listings assigned to that employee.

The new evidence requirements migration adds market and listing-type rules.
The admin catalogue, mobile submission form and Laravel validation use the
same rule. See the [API contract](api_contract_outline.md#ownership-evidence-and-public-verification)
for endpoints and fallback behavior. No new external service is required.

Development checks recorded 101 Laravel tests passing with 482 assertions
on SQLite, 14 Flutter tests passing, five web tests passing and a successful
web production build. Flutter analysis reported 65 diagnostics under the
nonfatal settings. The MySQL simultaneous booking confirmation test was
skipped because it requires MySQL and PHP pcntl. MySQL migration validation,
private storage rehearsal and the staff reassignment policy remain open.

The subsequent verification update added optional documented site visits
to ownership decisions and enforced the retention deadline between cleanup
runs. The web admin selects the report and visit date. Flutter and web
listing details display the inspection result separately. SQLite exercised
the additive migration and 102 backend tests passed (509 assertions).
All 15 Flutter tests and five web tests passed, the web production build
succeeded, and Flutter analysis reported 65 diagnostics. Reviewers
affiliated with an owning organization cannot download its evidence or
decide its verification cases.
The local disk retention test covered download, deadline enforcement,
cleanup retries, renewal and audit preservation using synthetic evidence.
Deployment storage and MySQL concurrency still require integration testing.

## Phase 1 continuation, 4 December 2026

Implemented report investigation in the web admin, configurable accepted
evidence options, nearby-location duplicate flags, and retention cleanup that
continues after a storage failure while preserving failed documents for retry.
The additive accepted-evidence migration is
`2026_12_03_000004_add_accepted_evidence.php`; existing records are preserved.

The mobile verification form now displays server-configured retention before
consent. The API records the current consent version and rejects stale versions.
Version changes require fresh consent; old clients can omit the version only
while the original `v1` policy remains active. The form reloads changed terms
without losing selected evidence. Configuration and rollout steps are in
`env_reference.md`; the response shape is in `api_contract_outline.md`.

Offer edits now use a market lock and record before/after prices and entitlements
with the acting administrator in the existing moderation audit table. Unchanged
retries do not create duplicate audit entries. No migration or dependency is
required for consent versioning or offer audit records.

Files in this continuation include `MarketplaceVerificationController.php`,
`MarketplaceCatalogController.php`, `config/marketplace.php`, `.env.example`,
the Flutter `marketplace_verification_screen.dart`, `MarketplaceTest.php`,
`MarketplaceRolloutTest.php`, and `evidence_policy_test.dart`.

Phase 1 is not signed off: browser interaction testing is blocked by the browser
tool's missing sandbox metadata, and Linux/MySQL concurrency and production-like
private-storage rehearsal still lack a configured runner. All changes remain
uncommitted for owner review.

Final local checks for this continuation: 114 Laravel tests passed with 656
assertions; one MySQL concurrency test skipped. All 19 Flutter tests passed.
Flutter analysis completed with 66 informational diagnostics and no errors or
warnings under the existing nonfatal settings. `git diff --check` passed.
Browser bootstrap was retried and still failed before connecting to a page.

The subsequent lodging form fix aligns title, description, occupancy and currency
with Laravel and saves photos and room types through their dedicated endpoints.
The host edit endpoint loads pending listings with authorization, and host links
now use UUIDs. Confirmed partial-save progress is reused on retry within the open
form. Lost server responses are not a guarantee of idempotency; check inventory
before recreating a listing after an ambiguous network failure or page reload.
Form controls are disabled while saving, image preview URLs are released, and
country/currency fetches expose retry states. Revoked staff no longer see owning
organization listings in either owner inventory.

Affected files: `HostLodgingController.php`, `OwnerPropertyController.php`,
`routes/api.php`, `HostLodgingEditTest.php`, `MarketplaceOrganizationTest.php`,
web `api/lodgings.ts`, `types/index.ts`, `AddLodgingPage.tsx`,
`HostLodgingPage.tsx`, new `saveLodging.ts` and `saveLodging.test.mjs`, and
`.github/workflows/checks.yml`. No migration or dependency is introduced.
The CI workflow now runs web unit tests and includes the new host contract and
organization isolation tests in its isolated MySQL job. This workflow has not
been executed remotely for the uncommitted changes.

Validation after the lodging fix: 116 Laravel tests passed (684 assertions),
one MySQL-only test skipped; seven focused host/organization tests passed
(122 assertions); eight web tests passed; the final web production build and
`git diff --check` passed. Flutter source was unchanged in this increment;
its preceding checkpoint remains 19 passing tests and 66 analysis infos.
No live payments, deployment, database reset, commit or push was performed.

## Phase 2 started, 4 December 2026

The owner authorized moving into Phase 2 with the Phase 1 external integration
checks still open. They remain release blockers, rather than completed checks.

The first increment adds `marketplace_subscriptions` through the additive
`2026_12_04_000001_create_marketplace_subscriptions` migration. Personal-account
trials snapshot the plan name, terms, country, currency and access dates. Trial
charges are zero; no payment is initiated or automatic renewal authorized.
One trial per account per market is enforced under the account lock. Both the
subscription purchase flag and an administrator-configured positive `trial_days`
are required; seed defaults enable neither. Cancellation is idempotent, audited,
and preserves access through the granted end date. Date checks enforce expiry
even before the hourly `marketplace:expire-subscriptions` command runs.

Laravel listing limits and feature checks use the subscription snapshot alongside
the free plan and temporary allowances. Changes to the catalogue or purchase
flag do not revoke an existing trial. Personal subscriptions do not grant
organization entitlements. Expiration preserves existing property records.

Flutter's catalogue links to subscription history and shows free trial controls
only for eligible configured offers. History supports loading/error/empty states
and cancellation; duplicate taps are guarded. No paid checkout was added.

Next increments: verified digital payment activation, paid billing periods and
grace periods, upgrades/downgrades/manual renewal, organization subscriptions,
listing selection after expiry, renewal notifications, promotion allowances,
scheduling and analytics, invoices/refunds, and store-compliant checkout.
Provider credentials and store products are required only for integration testing
and live activation; live collection still needs explicit owner authorization.

Files for the initial subscription increment: new `MarketplaceSubscription.php`,
`MarketplaceSubscriptionService.php`, `MarketplaceSubscriptionController.php`,
the subscription migration and `MarketplaceSubscriptionTest.php`; updated
`MarketplaceEntitlements.php`, `routes/api.php`, `routes/console.php`; new Flutter
`subscriptions_screen.dart` and `subscriptions_test.dart`; updated marketplace
catalogue and verification screens (the latter also fixes its retry callback).
Run normal additive migrations on a backed-up development/staging database before
testing these endpoints; no database reset is needed. No new secret or package
is required. For an isolated trial test, configure a positive plan `trial_days`
and enable `subscription_purchases` for that market. Both remain off by default.
Keep paid checkout disabled and run the scheduler to update expired statuses.

Initial validation: all 119 Laravel tests passed with 710 assertions, with the
MySQL-only concurrency test skipped. Flutter analysis completed with 69
informational diagnostics. The focused cancellation widget test passed after
fixing a Future returned from `setState`. The final full Flutter run passed all
20 tests; `git diff --check` also passed. Phase 2 is in progress, not complete.

### Included boosts increment

Added an additive `listing_promotions` migration, `ListingPromotion` model,
`ListingPromotionService`, `ListingPromotionController`, API routes and
`ListingPromotionTest`. Reservations use listing/account locks, calendar-month
allowance checks, exact request replay handling and immutable package terms.
Search ranking moves eligible promoted listings only within the existing result
page, capped at one sponsored position per four listings. Existing search filters
and result counts are preserved. Dates expire benefits without a scheduler.
Purchase flags do not revoke already-reserved benefits.

Flutter property details now link to `PropertyBoostScreen`, which supports
immediate or scheduled reservations, recent history, retry handling with the
same UUID, and a duplicate-tap guard. Flutter and web property cards display
the server-issued Sponsored label. The model's existing metadata field carries
the label; generated Flutter model files need no changes. No provider, payment
credentials or paid checkout is used. Trial and promotion flags remain disabled
by default. Apply the new migration before deploying the search changes.

Still outstanding in Phase 2: featured/homepage placement,
paid purchases and verified digital billing, subscription upgrades/downgrades,
manual renewals, paid grace periods and listing selection, organization billing,
notifications, invoices and refunds. The included boost implementation does not
claim those workflows are complete. No migration was run on the user's database.

The same increment adds aggregate promotion metrics and displays them in Flutter
history. Search impressions count delivered sponsored entries; views and
enquiries count active-period listing activity. These are not unique visitors
or attributed conversions. Atomic counters exclude owner activity and stop
after expiry. The metrics test exercises search, detail and contact endpoints,
including exclusion of the owner and expiration. No visitor identifiers are
stored for analytics. The contact counter is in the existing contact transaction.

Validation: final backend suite passed 123 tests with 756 assertions; the
MySQL-only concurrency test remains skipped. All 21 Flutter tests passed, and
the focused boost widget test passed again after the metrics display update.
Flutter analysis completed with 71 informational diagnostics. The web production
build and `git diff --check` passed. No live payments, commits or pushes were made.

### Development billing and paid promotion increment — 5 December 2026

This supersedes the earlier outstanding-work lists where the same behavior is
now implemented. Phase 2 remains in progress. See [the billing guide](phase2_billing_guide.md)
for configuration, schema changes, endpoint contracts, testing and remaining tasks.

Implemented verified mock subscription and promotion payments, manual renewal
and scheduled plan changes, organization subscription scope and staff limits,
listing selection, renewal reminders, payment history, bounded partial/full mock
refunds, and featured/homepage sections. Flutter includes package selection,
test checkout, billing records and confirmed pending-checkout cancellation.
Refunded promotions retain history without remaining visible or blocking new
reservations. Web admin billing uses a granular financial permission and audit logs.
Search query mapping now consistently applies location and price filters to both
organic and promoted results.

Principal new backend files: `SubscriptionBillingService`, `PromotionBillingService`,
`MarketplaceRefundService`, `MockMarketplaceGateway`, `SubscriptionBillingController`,
`SubscriptionRenewalReminder`, `SubscriptionBillingTest`, and migrations
`2026_12_04_000003_extend_marketplace_billing.php` and
`2026_12_05_000001_add_promotion_payment_links.php`. Existing payment, subscription,
promotion, entitlement, organization, browse, route, scheduler and seeder files
were extended. New mobile files include `billing_history_screen.dart`,
`listing_selection_screen.dart`, `promotion_packages_screen.dart` and
`promoted_property_strip.dart`, with billing/package widget tests. Web additions
include `AdminBilling.tsx`, `propertyQuery.ts` and its filter test.

Actual validation: full backend baseline 130 passed / 857 assertions, one MySQL
concurrency test skipped; final affected backend run after refund fixes and added
annual/staff tests: 12 passed / 158 assertions. Full Flutter suite: 24 passed.
Final analysis with `--no-fatal-infos`: exit 0, 77 informational notices, no errors
or warnings. Default analysis returned 1 because those notices are fatal by default.
Web tests: nine passed; web production build passed. Diff whitespace check passed.
The final affected Flutter rerun also passed all five billing, subscription and
promotion widget tests after the last UI changes.

No application database was migrated or reset; no real payment was collected.
Changes remain uncommitted/unpushed at the owner's request. External MySQL/browser
verification, store integration, production invoices, discount lifecycle and
premium dashboards remain open. Do not mark Phase 2 or later phases complete.

Scheduled public owner-plan discounts are now implemented using existing offer
terms, without a migration. Admins configure basis points and start/end dates;
Laravel computes integer discounted monthly/annual prices and snapshots checkout
amounts. Flutter displays the effective prices. Coupon codes and redemption quotas
are not part of this implementation. Validation: 13 backend tests / 168 assertions
passed, the Flutter catalogue test passed, and the web production build passed.
