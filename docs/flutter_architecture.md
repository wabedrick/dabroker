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

## Dependency checks

Run from `mobile_app/broker_app`:

```powershell
dart tool/check_architecture.dart
dart tool/check_architecture.dart --report
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

CI runs the architecture check before analysis and tests. It scans authored import/export directives, including conditional URIs. It rejects core/data imports into features, state/model/repository imports of screen/widget implementation files, and increases to the existing UI HTTP-client reference budget.

`tool/architecture_exceptions.json` records the 14 remaining UI libraries that still reference the shared HTTP client. Reduce the relevant budget or remove its entry when migrating a feature; do not add allowances for new features. This is a lightweight source guard, not a replacement for Dart's analyzer, code review, route validation or security testing. It cannot identify every indirect data-access shortcut or enforce all business ownership rules.

Negative probes verified that all three rules reject offending fixture code, followed by a passing valid fixture. The real project passes with zero dependency-rule violations.

## Validation for this pass

- All **500 Flutter tests passed**, including 28 new repository/controller/lifecycle cases. Existing save, guest-access and saved-page behaviors were checked before refactoring and again afterwards. The full suite caught an old test importing the site-visit parser from its widget; that test was migrated to the model import before the clean final run.
- App analysis and the CI-equivalent project analysis completed without errors or warnings. Existing informational notices remain, including Material import deprecations and older style/lifecycle lints outside this slice.
- The dependency guard passes; negative and positive fixture probes validated its three rules. An independent import-graph comparison confirms that the two existing presentation cycles have unchanged membership after accounting for moved files: this pass adds no new cycle.
- The hosted-staging Android debug APK built successfully. Its kernel contains the exact 15 key architecture sources, including all seven saved-listing files. The normal app was installed on the Samsung without clearing data; it was locked, so a fresh foreground launch check was deferred.
- No package versions, backend code or database schema changed in this task. The unrelated backend/Boost and outer Composer work in the workspace was preserved. No backend deployment is needed for this Flutter refactor.

## Remaining work, in priority order

1. **Marketplace subscriptions, billing and promotions.** Nine marketplace screen libraries still own requests and parse dynamic maps. Introduce typed account-scoped repository results and controllers, preserving idempotency keys, UTC schedules, pagination, backend validation and search-cache invalidation. This is the highest-value next slice because mistakes can affect money and entitlements.
2. **Verification and moderation commands.** Separate evidence loading, in-person overrides and approval/deletion requests from widgets. Keep server authorization authoritative and preserve the super-admin-only controls. Avoid placing permission policy in visual components.
3. **Media capability and remaining property shortcuts.** Move capability loading out of the photo-editor library, and route promoted listings/property-detail auxiliary requests through their owning repositories.
4. **Large listing screens.** The audit found `add_lodging_screen.dart` (751 lines), `lodging_detail_screen.dart` (1147), `lodging_list_screen.dart` (872), `add_property_screen.dart` (977), `home_screen.dart` (1050) and `property_detail_screen.dart` (1966). Extract commands/business rules before splitting visual sections; a file-size reduction alone is not a boundary fix. These are initial-audit counts, not limits.
5. **Navigation.** Imperative cross-screen navigation still creates two import cycles: a two-file catalog/subscriptions cycle and a larger presentation cycle covering 31 files. The shared core widget is no longer part of that cycle, but feature navigation remains cyclic. A central route map should be designed and reviewed separately, with tests for deep links, tabs, back stacks, guest access and session transitions before migration. This pass does not switch the app to `go_router`.
6. **Consistent failures.** Older repositories often throw strings while financial widgets inspect Dio errors. Standardize domain-facing failures incrementally, preserving actionable backend validation rather than replacing it with generic errors.

This is a tested architecture foundation and migration pattern, not a claim that every feature is fully migrated, every import cycle is eliminated, or the application is leak-free.

References: the installed `flutter-architecture` skill, [Flutter architecture guidance](https://docs.flutter.dev/app-architecture/guide), and [Flutter recommendations](https://docs.flutter.dev/app-architecture/recommendations).
