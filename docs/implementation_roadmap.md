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
