# DaBroker Flutter architecture

## Decision

Keep the existing feature-first structure, Riverpod for state and dependency injection, Dio for transport, and repositories for data access. The app already has useful boundaries for properties, lodgings, auctions and inquiries. A second dependency-injection container, a new state framework, or a whole-project folder rename would add migration work without fixing the observed problems.

Use this dependency path for new and migrated features:

```mermaid
flowchart LR
    View[Screen / widget] --> State[Controller / presentation state]
    State --> Contract[Repository contract]
    Adapter[HTTP repository adapter] -. implements .-> Contract
    Adapter --> Transport[Shared Dio client]
    Transport --> API[Laravel API]
    Wiring[Riverpod composition] -. injects .-> State
    Wiring -. constructs .-> Adapter
```

Views render state and forward intent. Controllers own selection, loading, commands and request ordering. Repositories map external responses to application models. Platform services own SDK subscriptions and dispose them. Add a repository interface where an external dependency needs substitution in tests; do not create a pass-through use case for every method.

`core/` contains infrastructure and generic UI. It must not import or export feature implementation files. Shared entities already used across several capabilities, such as Property, Lodging and User, remain in `data/models/`; relocating them now would create unrelated churn. New feature-specific models belong to their feature.

## Audit and implemented first pass

The initial audit covered 184 authored Dart files, excluding generated `.g.dart` and `.freezed.dart` sources.

| Finding | Before | After this pass |
|---|---:|---:|
| Imports from shared infrastructure into feature implementations | 4 | 0 |
| State/provider files importing screen/widget implementation | 1 | 0 |
| UI libraries referencing `dioClientProvider` | 16 | 14 |
| Screens over 700 lines | 6 | 6; listed below for incremental work |

The HTTP count is a source-level audit: it includes providers co-located in widget files, such as photo-capability loading. It is not a complete semantic count of all possible network operations. There are now 193 authored Dart files, reflecting the new boundaries, not additional product features.

### Saved listings: a complete reference slice

Ownership moved out of `core/widgets/` and Profile into `features/saved_listings/`:

- `models/saved_listing.dart`: typed saved property/lodging entries and an immutable page.
- `repositories/saved_listings_repository.dart`: a domain-facing contract without Dio or widgets.
- `repositories/dio_saved_listings_repository.dart`: the existing favorite endpoints, response validation, pagination mapping and typed model conversion. No Dio response or raw response map reaches the screen.
- `providers/saved_listing_controller.dart`: save/remove confirmation, duplicate-tap handling, errors, paging and stale-response protection. Controllers take repositories and callbacks, not `Ref` or widget contexts.
- `providers/saved_listing_providers.dart`: repository construction, account scoping and the existing property-feed update callback.
- `screens/saved_listings_screen.dart` and `widgets/saved_listing_button.dart`: UI and navigation. Variable saved-list content is built lazily.

Confirmed save state remains shared across cards and details for the current account. Failed writes keep their previous state. Page selection resets when changing property/lodging kind; older requests cannot overwrite a newer selection. Account changes dispose the previous controllers, discard pending results and reset saved-list state. The page controller is released when the screen is left.

Existing routes, endpoint paths, HTTP verbs, heart behavior, guest sign-in flow, feedback copy and property-feed synchronization are preserved. All internal callers were migrated; the old core widget and Profile screen files were removed after checking their references.

### Notifications: infrastructure and feature ownership

`core/notifications/notification_service.dart` is now platform-independent. It accepts a `PushMessagingClient` and refresh/token callbacks. `firebase_push_messaging.dart` adapts the Firebase SDK to that capability. Feature providers decide which counters to refresh and when an authenticated account can register a device token. Core no longer imports the notification feature or reads application providers.

Initialization is shared across concurrent callers. All three subscriptions are owned and cancelled by the service. SDK/callback failures stay within optional notification setup; callbacks and late token reads are ignored after disposal. The application still starts notification setup after the destination's first frame, preserving the startup work.

Counter and notification-list state is scoped to account identity. Counter refreshes share an in-flight operation and await its actual completion. Newer notification-list requests supersede older ones. Disposed notifiers do not publish late results. Signing in also retries token registration, including the registration-to-login transition for the same user ID.

The background handler now belongs to the notification feature. It supplies both preferences and application-directory overrides to its isolated container. It awaits the repository operation directly before disposing that container. Previously, creating an auto-fetching notifier and immediately calling refresh could return early while its request was still in progress, and the directory dependency was missing.

Firebase background/foreground delivery and permission prompts still need a real configured-Firebase smoke test; unit tests validate the adapter-independent lifecycle, not delivery by Google's servers.

### Inquiry model ownership

`SiteVisitData` and its existing parser moved from `widgets/site_visit_card.dart` to `models/site_visit_data.dart`. Conversation state depends on the model, and the card renders it. Parsing behavior is unchanged.

## Billing migration

The next incremental slice migrates billing history and payment receipts. It uses the same Riverpod and Dio stack without changing routes or payment availability:

- `features/marketplace/models/billing.dart` defines immutable payment, page, receipt, refund and safe-failure types. `marketplace_money.dart` formats exact minor units using `BigInt`, including unknown precision, negative adjustments and large string amounts.
- `repositories/billing_repository.dart` is the replaceable domain contract. `dio_billing_repository.dart` owns request paths, pagination, JSON validation and transport-error translation. Receipt decoding accommodates Laravel's receipt schema, which omits the provider field included in history. Server validation stays actionable; SQL diagnostics and Dio objects never reach the view.
- `providers/billing_controller.dart` owns page selection, request generations, cancellation eligibility, duplicate-write suppression and retry state. Controllers do not depend on `Ref`, Dio or widget contexts. A cancellation POST never invents a local payment status: the subsequent receipt GET confirms the result. A failed refresh offers a read retry rather than automatically repeating the cancellation.
- `providers/billing_providers.dart` constructs repositories and route-local controllers. Account identity changes dispose previous controllers; late results cannot overwrite the new account's state. Leaving the route releases its state. Separate billing routes do not share pages or errors.
- `screens/billing_history_screen.dart` renders typed state, shows confirmation dialogs and navigates. The promotion-package screen now imports the money model directly rather than obtaining a financial formatting utility from another screen.

The existing development-only cancellation restriction, sandbox labels, server cancellation capability, receipt/refund details, endpoint bodies and refresh after returning from a receipt remain intact. Server authorization remains authoritative. This migration neither enables real checkout nor changes subscription entitlements.

After the billing migration, the authored Dart count was **199** and the UI HTTP-client reference budget decreased from **14 to 13 libraries**. Billing no longer accesses the shared client from a widget. Subscription checkout, promotion reservation and scheduling retain their existing marketplace regression coverage.

## Subscription management migration

Subscription overview/history, cancellation, active-listing selection and the owner-dashboard plan summary now use a typed `SubscriptionRepository`. `DioSubscriptionRepository` validates the Laravel response shapes, maps dates and numeric fields, preserves nullable/unconfigured limits, and translates transport errors into safe `SubscriptionFailure` values. Models and controllers never import screens or Dio.

`SubscriptionsController` owns account selection, pagination, simultaneous overview/history loading, cancellation state and request ordering. Personal/organization switches reset the page. Late responses from an older scope cannot replace the current account's data or trigger property-feed refreshes. Cancellation checks the selected history entry's server capability, suppresses duplicate writes and reloads the server snapshot; already granted access dates are preserved. Failed post-cancellation refreshes offer a read retry rather than silently repeating a write. Missing plans stay absent rather than becoming invented free subscriptions.

`ListingSelectionController` owns an immutable selected-ID set and enforces the loaded limit. Unknown IDs, an unconfigured limit, an empty option list and an over-limit selection cannot be saved. A zero allowance still permits deliberately clearing the available selection. Saving freezes the submitted choices, blocks duplicate writes, keeps choices after failure and reports success only while the controller is still active. A successful save refreshes an already-created property feed once. It does not create a feed or a network request solely to invalidate one.

`subscription_providers.dart` constructs route-local controllers scoped to authenticated account identity and wires property-feed refresh callbacks. Disposed/account-replaced controllers ignore late data and command completions. Screens retain confirmation, navigation, feedback and rendering. `ListingOrganization` now lives in a model library; its callers import that type directly instead of depending on a screen's type declaration.

After subscription management migrated, the app had **205 authored Dart files** and **11 remaining UI HTTP-client libraries**. That slice preserves market/organization request parameters, grace-period messaging, server cancellation restrictions, access dates, listing records and backend authorization. It does not enable checkout or change plan prices.

## Catalogue and checkout migration

`CatalogRepository` returns immutable markets, offers, currency information and rollout capabilities. Its Dio adapter owns the existing country/catalogue requests, trial creation and checkout preparation. It validates prices, response shapes and capability flags, maps effective monthly/annual prices and feature overrides, and translates HTTP failures into safe `CatalogFailure` values. Prices use exact `BigInt` minor units; UGX grouping and currencies with decimal precision retain their existing display behavior.

`CatalogController` owns market selection, response ordering, billing-account selection, trial/checkout eligibility and route-local retry keys. An invalid initial country selects the first active market; an empty market list never produces a request to an invalid catalogue URL. Older responses cannot overwrite the selected market. A timeout keeps the checkout key for the exact country/plan/interval/organization selection, including after switching away and back. Confirmed success releases that key, so a later deliberate checkout receives a new one. Account changes replace the controller and discard old command replies and retry state.

Checkout remains gated by debug mode, sandbox availability, the purchases rollout and an eligible paid owner plan. Trials remain personal and require the configured trial allowance. Commands lock account and market changes until completion and until their destination route closes. Failures retain the current offers and support manual retries; the app does not automatically repeat financial writes. The view owns navigation/feedback and renders typed state without direct HTTP access. The active-listing link now passes the chosen organization instead of opening personal listings for an organization account.

After catalogue/checkout migrated, the count was **210 authored Dart files** and **10 remaining UI HTTP-client libraries**. That migration keeps endpoint bodies, server-side price calculation and release/sandbox restrictions intact. No real checkout is enabled.

## Promotion packages and included boosts

`PromotionRepository` and its Dio adapter own the property promotion catalogue, paginated history, included reservation and package checkout endpoints. Typed models validate allowance/counter strings, dates, exact prices and response shapes. Both screens render typed state and forward intents; they no longer import Dio, the shared HTTP provider, UUID generation or transport-error parsing.

`PropertyBoostController` owns reservation eligibility, schedule/key selection, independent catalogue/history request generations and deduplicated paging. Only the latest history request may merge results. Duplicate page loads are suppressed. A failed reservation retains its key and selection for a manual retry. Explicitly confirming a new schedule or selecting Start now rotates the included-boost key; cancelling either picker makes no change. Confirmed reservation success stays recorded even if the follow-up catalogue/history reads fail, preventing another write while the owner retries the reads. A cached property feed is refreshed once after success, without eagerly constructing an unused feed.

`PromotionPackagesController` keeps keys for each package/start-time selection across uncertain replies and confirmed checkout preparation. Returning to the same selection resolves the same checkout rather than creating another payment. Account/property scope is supplied by route-local providers; account changes dispose old controllers and suppress their late replies and feed callbacks. Release/debug and sandbox availability checks remain in the controller, while the server continues to enforce authorization, pricing and eligibility.

Schedule policy lives in pure models/controllers with an injected clock. Included boosts must start before the monthly reset and leave enough time for the full boost before the subscription ends. Missing reset metadata retains the existing local month-end fallback. Package selection retains the picker’s 89th-day inclusive horizon. Dates are displayed in the device’s local time, and only the repository converts confirmed selections to UTC API strings. A cancelled or invalid selection never mutates the retry key. An uncertain scheduled request can still be retried with its original key after its start time, so the server can resolve an already-created reservation.

There are now **215 authored Dart files** and **8 remaining UI HTTP-client libraries**. Promotion writes, scheduling, retry keys and history are migrated without changing backend code, payment rollout or advertising claims.

## Owner statistics

`OwnerStatisticsRepository` and its Dio adapter own the `/owner/statistics` request. The adapter validates the page envelope, listing ids/titles/statuses and non-negative counters (including numeric strings), and maps transport errors to `OwnerStatisticsFailure`. A 403 reply is preserved as an entitlement failure, so the screen can show the plan message rather than a generic error.

`OwnerStatisticsController` owns range selection (7, 30, 90 or 365 days), pagination and request generations. Changing the range returns to page 1, and only the latest request may update state. A failed page shows the error rather than the previous page's counts, and Retry repeats the same range and page. A route-local family key scopes the controller to its country/organization, and an account change disposes it. The screen no longer imports Dio or the shared HTTP provider. Its header now scrolls with the results, so the counts and pagination stay reachable at double text size on a 320 px screen.

There are now **220 authored Dart files** and **7 remaining UI HTTP-client libraries**. The endpoint, query parameters and backend entitlement checks are unchanged.

## Owner verification

`VerificationRepository` and its Dio adapter own the owner's verification status, listing evidence requirements, email contact codes and evidence uploads. The adapter validates case lists, contact flags, the evidence storage policy and per-listing document limits. It reads selected photos before sending anything, so an unreadable file fails without a partial upload. A 422 reply about `consent_version` becomes an expired-consent failure. The owner dashboard summary uses the same repository instead of parsing the response itself.

`VerificationController` owns the selected documents (capped by the server maximum), consent, the busy state and separate request generations for status and requirements. A refresh keeps the last status visible while it loads. Consent is cleared whenever the storage policy changes. If the server rejects a stale consent version, the old policy is hidden and reloaded, and the owner must agree again; the chosen photos are kept. A failed upload keeps the selection for a manual retry, and nothing is retried automatically. A successful upload clears the form and refreshes the status. The image picker remains in the view because it is platform UI. The screen no longer imports Dio or the shared HTTP provider. Its request statuses now sit under each title, because a trailing status overflowed at double text size.

There are now **225 authored Dart files** and **6 remaining UI HTTP-client libraries**. Endpoints, form fields and server-side review rules are unchanged.

## Admin verification and deletion review

`AdminReviewRepository` (in `features/admin/data`) and its Dio adapter own the verification queue, the deletion-request queue, decisions, private evidence downloads and super-admin in-person verification. The adapter keeps the no-cache policy for queues. It validates cases, deletion requests, owner/lodging review details and evidence bytes. Image evidence is recognised by its file signature; anything else is shown as a PDF to review on the website.

Which decisions an administrator is offered is now a pure, tested policy (`availableDecisions`, `isOwnSubmission`, `decisionReady`) rather than widget code. Only super admins see pending deletion decisions, administrators never see decisions on their own submissions, rejections and suspensions need a reason, and approvals need the evidence (and, for ownership, the location) confirmed. These rules only hide controls; the server still authorizes every decision, and the in-person override is still offered only when both the server allows it and the account is a super admin.

`AdminReviewController` owns filters, pagination, request generations and one in-flight decision or evidence download at a time. Failures stay on the affected card so the reviewer can retry without repeating their checks, and nothing retries automatically. A saved decision reloads the queue and refreshes the dashboard counts. `InPersonVerificationController` records which super admin opened the dialog. A different account, or one that lost the super-admin role, cannot complete it, even if the change happens during the request. The owner overview widget now renders a typed `OwnerReview`.

There are now **230 authored Dart files** and **4 remaining UI HTTP-client libraries**. Endpoints, request bodies and server-side authorization are unchanged.

## Organizations, listing media and the last UI shortcuts

`OrganizationRepository` types organizations (name, representative, listing authorization) and employees. `OrganizationsController` owns paging, register/add/revoke commands and stale-reply suppression, and validates employee account IDs before sending. The rule for which organizations can own a listing (`OrganizationSummary.selectable`) lives on the model.

The listing photo capability check moved from the photo-editor widget to `core/media/photo_capabilities.dart`, a repository shared by both listing wizards. If ordering support is unknown or unreachable, it is treated as off, as before. Promoted listings moved to `PromotedPropertyRepository`, which also owns the homepage-then-featured fallback that previously sat in the widget. Listing reports go through `ListingReportRepository`. Admin listing decisions now raise `ModerationFailure` (safe message plus `needsVerification`), so the admin screens no longer inspect Dio errors.

**Result:** no screen or widget reaches the network directly. Dio is confined to repositories, API clients and `core/api`.

## Dependency checks

Run from `mobile_app/broker_app`:

```powershell
dart tool/check_architecture.dart
dart tool/check_architecture.dart --report
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

CI runs the architecture check before analysis and tests. It scans authored import/export directives, including conditional URIs, and rejects:

- `core/` or `data/` importing feature implementations;
- providers, models or repositories importing screens or widgets;
- screens or widgets that use `dioClientProvider`, import `package:dio` or `package:http`, or import `core/api/dio_client.dart`.
- screens or widgets that import a `repositories/` file or use any `*RepositoryProvider`;
- screens or widgets that declare a provider (providers live in `providers/` folders).

The former budget file (`tool/architecture_exceptions.json`) was removed once the last UI shortcut was migrated. There are no exceptions: new features add a repository and a provider or controller. Probes confirmed that a screen importing Dio, importing the HTTP client and using the HTTP client provider triggers all three UI rules and a failing exit code. This is a lightweight source guard, not a replacement for Dart's analyzer, code review, route validation or security testing. It cannot identify every indirect data-access shortcut or enforce all business ownership rules.

Negative probes verified that all three rules reject offending fixture code, followed by a passing valid fixture. The real project passes with zero dependency-rule violations.

## Validation for the first pass

- All **500 Flutter tests passed**, including 28 new repository/controller/lifecycle cases. Existing save, guest-access and saved-page behaviors were checked before refactoring and again afterwards. The full suite caught an old test importing the site-visit parser from its widget; that test was migrated to the model import before the clean final run.
- App analysis and the CI-equivalent project analysis completed without errors or warnings. Existing informational notices remain, including Material import deprecations and older style/lifecycle lints outside this slice.
- The dependency guard passes; negative and positive fixture probes validated its three rules. An independent import-graph comparison confirms that the two existing presentation cycles have unchanged membership after accounting for moved files: this pass adds no new cycle.
- The hosted-staging Android debug APK built successfully. Its kernel contains the exact 15 key architecture sources, including all seven saved-listing files. The normal app was installed on the Samsung without clearing data; it was locked, so a fresh foreground launch check was deferred.
- No package versions, backend code or database schema changed in this task. The unrelated backend/Boost and outer Composer work in the workspace was preserved. No backend deployment is needed for this Flutter refactor.

## Validation for the billing migration

- The complete Flutter suite passed **531 tests**, including **31 added billing cases**. Tests cover endpoint contracts, the actual receipt schema, exact money/refunds, invalid payloads, safe transport failures, pagination races, cancellation eligibility and duplicate taps, failed cancellation/refresh retries, route disposal and account changes. Existing subscription, boost and promotion-package regressions also pass.
- Project analysis completed with **zero errors and zero warnings**; 165 existing informational notices remain. The architecture guard passes for 199 authored Dart files and 13 legacy UI HTTP-client libraries. Import-graph comparison confirms unchanged membership of the two existing cycles (2 and 31 files), with no new cycle.
- The staging Android debug APK built successfully. All nine application/billing source files checked against its kernel match the workspace. It was installed on the connected Samsung without clearing data. The phone was locked, so a fresh foreground launch check was deferred.
- No dependency versions, backend code or database schema changed. HTTP behavior is tested through repository fakes and intercepted Dio requests; this is not a live payment-provider acceptance test. No real checkout was enabled or charged, and no backend deployment is needed.

## Validation for subscription management

- The full Flutter suite passed **572 tests**, including **41 added subscription cases**. The unchanged overview/history, cancellation, organization-selection and owner-management tests passed before migration. New tests cover repository contracts and invalid payloads, cancellation/access preservation, concurrent account/page requests, quota validation, immutable save snapshots, manual retries, duplicate writes, logout during requests and feed-refresh callbacks. Confirmation dialogs and listing selection also pass at 320 px width with double text size in both themes.
- Project analysis completed with **zero errors and zero warnings**; 164 informational notices remain. The architecture guard passes for **205 authored Dart files** with **11 remaining UI HTTP-client libraries**. Import-cycle membership remains unchanged at 2 and 31 files; this migration introduces no new cycle.
- The staging Android debug APK built successfully. All 14 changed/application sources checked against its kernel match the workspace. It was installed on the connected Samsung without clearing app data. The phone locked during the launch check, so foreground interface confirmation remains deferred.
- No dependency versions, Laravel code or database schema changed. Tests use fakes/intercepted HTTP requests rather than live payments; checkout remains unchanged and no backend deployment is required.

## Validation for catalogue and checkout

- The complete Flutter suite passed **608 tests**, including **36 added catalogue/checkout cases**. Coverage includes exact monthly/annual prices, malformed responses, market selection/races, scope isolation, checkout eligibility, timeout-key reuse and key rotation after confirmed success, duplicate commands, trial navigation and organization-scoped listing selection. The three checkout widget tests passed again after a test-helper naming cleanup.
- Project analysis passed with **zero errors and zero warnings**. Targeted analysis after the helper cleanup leaves only its Material import deprecation notice. The architecture guard passes for **210 authored Dart files** and **10 remaining UI HTTP-client libraries**. The two existing import cycles retain the same membership (2 and 31 files); no new cycle was added.
- The staging Android debug APK built successfully. All seven application/catalogue sources checked against its kernel match the workspace. It was installed on the connected Samsung without clearing data. Checkout interactions were validated with intercepted HTTP/widget tests, not live provider payments.
- No package versions, Laravel code or database schema changed. The existing debug/sandbox controls and server-owned pricing remain intact. No backend deployment is needed.

## Validation for promotions

- The full Flutter suite passed **648 tests**, including **40 added promotion cases**. The eight existing promotion tests passed before and after migration. New coverage includes UTC request bodies and device-local scheduling boundaries, leap-year fallback dates, quota eligibility, picker cancellation, exact prices, pagination races/deduplication, key reuse and rotation, failed post-success refreshes, disposal and account replacement. Both screens retain their enlarged-text/theme checks; package cards also pass at 320 px width and double text size.
- Project analysis completed with **zero errors and zero warnings**; 163 informational notices remain. The dependency guard passes for **215 authored Dart files** and **8 remaining UI HTTP-client libraries**. The two existing import cycles retain unchanged membership (2 and 31 files); no new cycle was added.
- The staging Android debug APK built successfully. All eight application/promotion sources checked against its kernel match the workspace. The updated app was installed on the connected Samsung without clearing data. Promotion interactions were verified through automated widget tests rather than live provider payments.
- No dependency versions, Laravel code or database schema changed. HTTP tests use fakes/interceptors rather than live charges. Release/sandbox gates, server authorization and server-owned pricing remain in place; no backend deployment is needed.

## Validation for owner statistics

- The full Flutter suite passed **672 tests**, including **24 added statistics cases**. Coverage includes query parameters for personal/organization scope, payload validation, 403 entitlement mapping, range/page transitions, stale-reply suppression, retrying a failed page, disposal and account changes. The widget test checks the layout at double text size on a 320 px screen in both themes. It found the zero-height results area and the pagination overflow, and both were fixed.
- Analysis reports no errors or warnings; only the existing informational notices remain. The architecture guard passes for **220 authored Dart files** with **7 remaining UI HTTP-client libraries**.
- No dependency versions, Laravel code or database schema changed. No backend deployment is needed.

## Validation for owner verification

- The full Flutter suite passed **707 tests**, including **35 added verification cases**. The three existing evidence-policy tests passed after their fixtures gained the auth override and the `owner_verified` flag the server always sends. New coverage includes the endpoint contracts, multipart fields/files, malformed payloads, safe server errors, unreadable photos, generation races, consent/policy changes, expired consent, duplicate taps, manual retry, disposal and account changes. It also covers the email code flow, listing requirements with retry, and enlarged text in both themes at 320 px.
- Analysis reports no errors or warnings. The architecture guard passes for **225 authored Dart files** with **6 remaining UI HTTP-client libraries**.
- No dependency versions, Laravel code or database schema changed. The photo picker was exercised through a mocked platform channel, not on a device. No backend deployment is needed.

## Validation for admin review

- The full Flutter suite passed **739 tests**, including **32 added admin review cases**. All 51 existing admin workflow and lodging tests passed unchanged, including super-admin-only controls, role revocation, self-review blocking, deletion confirmation, account changes during in-person review and enlarged text in both themes. New coverage includes query/endpoint contracts, malformed payloads, the decision policy matrix, generation races, single in-flight commands, card-level failures with manual retry, PDF evidence and disposal.
- Analysis reports no errors or warnings. The architecture guard passes for **230 authored Dart files** with **4 remaining UI HTTP-client libraries**.
- No dependency versions, Laravel code or database schema changed. No backend deployment is needed.

## Validation for the final data-access migration

- The full Flutter suite passed **770 tests**, including 8 organization repository/controller tests. The existing organization-selection, wizard, admin (83) and property tests pass; their only change is importing the photo capability provider from its new location and adding the auth override that route-scoped controllers watch.
- Analysis reports no errors or warnings. The architecture guard passes for **248 authored Dart files** with **no UI network access**.
- An import-graph pass finds cycles only among presentation files: a 2-file catalogue/subscriptions cycle and a 33-file cycle of 26 screens and 7 widgets (previously 31; the new Activity navigation and organization screens link to other screens). Providers, repositories, models and core have no cycles.

## Remaining work, in priority order

1. **Navigation — done.** The app uses `go_router` (see `docs/navigation_routing_design.md`): one route table in `lib/app/router.dart`, one sign-in/staff policy, a stateful tab shell, ID-based routes for links and notifications, and `brokerapp://open/<path>` links. There are no import cycles in `lib/`, and the architecture guard now fails on any new one.
2. **Consistent failures — done.** The eight older repositories (auth, auctions, bookings, consultations, inquiries, lodgings, notifications, properties) now throw `RequestFailure` (`lib/core/errors/request_failure.dart`) instead of strings. It keeps the safe user message, the HTTP status and Laravel's per-field validation messages; its `toString()` is the message, so existing callers that display `error.toString()` are unchanged. Callers can branch on `statusCode` or `fieldErrors` rather than matching text.
3. **Large listing screens — done.** Each screen now forwards intents to tested rules and controllers, and its sections live in widget files:
   - Property detail (1,929 → 661 lines): `PropertyDetailFacts` (display rules), `PropertyDetailController` (load, availability, owner contact, viewing requests, reports), section and inquiry-sheet widgets.
   - Lodging detail (1,138 → 615): `LodgingBookingDraft` (room/guest limits, price limit, request body), `LodgingDetailFacts`, `LodgingDetailController` (lodging, room inventory, availability, ratings), `LodgingBookingSheet`.
   - Property home (1,013 → 329): `PropertyBrowseFilters` (filter transitions and search bar text), filter sheet, results feed and `NotificationAction` widgets.
   - Lodging list (869 → 316): `LodgingBrowseText` and type labels, stay-search commands on `LodgingListNotifier`, browse widgets.
   - Listing wizards (add property 992 → 697, add lodging 765 → 496): `PropertyListingDraft` and `LodgingListingDraft` (starting values, validators, invalid step, payload), plus the shared `ListingWizardSteps` mixin and `ListingCoordinateFields`.
4. **No repository use in UI — done.** The duplicate `lodgings/providers/lodging_provider.dart` was deleted (nothing imported it). The four UI files that read repositories now go through controllers:
   - Property and lodging room management: `RoomListController` (`lib/core/providers/room_list_controller.dart`) with `propertyRoomsProvider` and `lodgingRoomsProvider`. A failed lodging room delete is now reported instead of being ignored.
   - Auction scheduling: `AuctionSchedule` (time and amount rules, request body) and `auctionSchedulingProvider`.
   - Admin deletion requests: `deletionRequestProvider`.
   - `propertyByIdProvider` and `lodgingByIdProvider` moved from widget files to `providers/`; the auction detail screen's time and bid-history providers moved to `auction_providers.dart` (formatting in `models/auction_display.dart`).
   The guard now fails if a screen or widget imports a repository, uses a repository provider or declares a provider; probes confirmed each rule fires.

This is a tested architecture foundation and migration pattern, not a claim that every feature is fully migrated, every import cycle is eliminated, or the application is leak-free.

References: the installed `flutter-architecture` skill, [Flutter architecture guidance](https://docs.flutter.dev/app-architecture/guide), and [Flutter recommendations](https://docs.flutter.dev/app-architecture/recommendations).
