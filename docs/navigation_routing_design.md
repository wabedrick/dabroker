# Navigation and routing design (proposal)

Status: **approved** (go_router, `brokerapp://` links in step 2, return to the linked page after sign-in). All five steps are done.

**Sequencing change (step 1):** the bottom tabs stay in `MainScreen` until step 5. A `StatefulShellRoute` gives every tab its own navigator. Until all ~100 `Navigator.push` calls go through the router, those pushes would open detail pages *inside* the tab, with the bottom bar visible, which is a visible change. The shell therefore moves to step 5, after every destination is a route at the root level.

## Why change navigation

Screens open other screens by constructing them directly (`Navigator.push(MaterialPageRoute(builder: (_) => SomeScreen(...)))`). The app has about 100 such push sites across 45 destination screens. This causes four concrete problems:

1. **Import cycles.** Because screens import each other, 35 presentation files form two import cycles: a 2-file catalogue/subscriptions cycle and a 33-file cycle of 26 screens and 7 widgets. Data and logic layers have no cycles; navigation is the remaining source.
2. **Session expiry does not navigate.** When the server rejects an expired session, the auth state is cleared, but the user stays on the current screen. Sign-out works only because each flow calls `pushAndRemoveUntil` by hand (welcome, login, registration, email verification, reset password and profile each do their own).
3. **Links do nothing.** Android and iOS already register the `brokerapp://` scheme, but nothing in the app reads incoming links. Notification targets (`booking`, `inquiry`, `auction`, …) are mapped to screens in a hand-written switch (`activity_navigation.dart`). Push notifications, when added, would need the same mapping again.
4. **Access rules are scattered.** Each admin screen checks staff access itself; the Profile tab pushes Login for guests; protected actions check sign-in inline. These checks should stay (defence in depth, and the server is authoritative), but there is no single place that keeps signed-out or non-staff users away from protected destinations.

## Decision

Use **`go_router` 14.8.1**, which is already a declared dependency (unused today) and is the Flutter team's recommended router, with a single route table as the composition root.

- **Paths as the contract.** Every destination gets a path (`/properties/:id`, `/bookings/:id`, `/admin/review`, …). Screens navigate with small location helpers (`context.push(AppRoutes.property(id))`), never by constructing another screen.
- **One router file imports screens.** `lib/app/router.dart` is the only file that imports screens to build routes. Screens import `lib/app/routes.dart` (paths and helpers only), so screen-to-screen imports, and therefore the cycles, disappear.
- **Typed helpers, no code generation.** Hand-written helpers (`AppRoutes.booking(id)`) are enough for ~45 routes and avoid adding `go_router_builder`. This can be revisited if routes grow substantially.

## Route table

| Area | Paths | Access |
|---|---|---|
| Start | `/splash`, `/welcome`, `/login`, `/register`, `/verify-email`, `/forgot-password`, `/reset-password` | Signed-out flows; signed-in users are redirected to `/` |
| Main tabs (shell) | `/` (properties), `/lodgings`, `/auctions`, `/profile` | Browse tabs open to guests; `/profile` needs sign-in |
| Browse details | `/properties/:id`, `/compare?left=&right=`, `/lodgings/:id`, `/lodgings/:id/rooms/:roomId`, `/lodgings/map`, `/auctions/:id` | Guests allowed; search remains a bottom sheet and the property map remains a toggle on the home tab |
| Account | `/notifications`, `/saved`, `/bookings`, `/bookings/:id`, `/chats/:id`, `/profile/edit` | Signed in |
| Owner / host | `/owner`, `/owner/properties`, `/owner/properties/new`, `/owner/properties/:id/edit`, `/owner/properties/:id/rooms`, `/owner/properties/:id/boost`, `/owner/properties/:id/promotions`, `/owner/properties/:id/auction/new`, `/owner/inquiries`, `/host/lodgings`, `/host/lodgings/new`, `/host/lodgings/:id/edit`, `/host/lodgings/:id/rooms`, `/host/reservations` | Signed in; server enforces ownership |
| Marketplace | `/marketplace/verification?kind=&subject=&employee=`, `/marketplace/catalog`, `/marketplace/subscriptions`, `/marketplace/billing`, `/marketplace/statistics`, `/marketplace/organizations`, `/marketplace/organizations/:id/members`, `/marketplace/listing-selection` | Signed in |
| Admin | `/admin`, `/admin/review?property=&lodging=`, `/admin/deletions`, `/admin/properties`, `/admin/lodgings`, `/admin/users`, `/admin/moderation-logs` | Active admin or super admin (existing `canAccessAdministration`) |

## Key behaviours

**Tabs keep their state.** The bottom navigation becomes a `StatefulShellRoute.indexedStack` with four branches. This matches today's `IndexedStack`: each tab keeps its scroll position and back stack, and a tab is built only when first opened.

**One sign-in policy.** The router's `redirect` reads the auth state (refreshing when it changes):

- While the saved session is being restored, stay on `/splash` (today's startup flow, unchanged in timing).
- A signed-out user opening a protected path goes to `/welcome?from=<path>`, and returns to that path after signing in.
- A signed-in user opening `/welcome` or `/login` goes to `/`.
- **Session expiry and sign-out are handled automatically**: when the account is cleared, protected screens redirect to the welcome screen. The manual `pushAndRemoveUntil` calls are removed.
- Non-staff accounts opening `/admin/...` are redirected to `/` (the admin screens keep their own access check, and the server remains authoritative).

**Routes take IDs, not objects.** Several screens currently require a whole object: `BookingDetailScreen(booking)`, `RoomDetailScreen(room)`, `ComparePropertiesScreen(left, right)`, `CreateAuctionScreen(property)`, `ManageRoomsScreen(property)`, `HostLodgingRoomListScreen(lodging)`, `EditProfileScreen(user)` and the edit wizards. Each route takes an ID and loads the record through its repository, as `PropertyDetailScreen` already does. An object passed as `extra` is used only as initial data so the screen appears instantly. Links and restored routes still work without it.

**Pickers and results stay imperative.** Flows that return a value (location picker, organization picker, dialogs, the owner-selection field) use `context.push<T>()` and `context.pop(value)`. These are modal choices, not destinations, so they get no public link.

**Unsaved-work prompts keep working.** The listing wizards' `PopScope` discard prompts are kept and tested with system back, the app bar back button and Android predictive back.

**Links.** `brokerapp://property/<id>`, `brokerapp://lodging/<id>`, `brokerapp://auction/<id>`, `brokerapp://booking/<id>`, `brokerapp://chat/<id>` and the admin queues map onto the route table. Notification targets resolve through the same table, replacing the hand-written switch, and push notifications can reuse it later. HTTPS app links (opening `https://<domain>/...` in the app) need a verified domain and hosted `assetlinks.json` / `apple-app-site-association`; they are a later step.

## Guard rule

`tool/check_architecture.dart` fails on **any import cycle** in `lib/`, naming the files involved; it runs in CI before analysis and tests. A probe with two screens importing each other fails the check.

The original wording ("a screen must never import another screen") was narrowed while implementing. A few screens still push another screen directly, and that is intentional: the auth sub-flow (Welcome → Sign in → Register → Verify), pickers that return a value (organization owner, map location), and room details. These are one-way imports and form no cycles. Cycles were the actual problem, so they are what the guard forbids.

## Migration plan

Each step is a separate, tested commit that leaves the app fully working. Pushes not yet migrated keep working, because `Navigator.push` still operates on top of the router's navigator.

| Step | Change | Checks |
|---|---|---|
| 0 | Characterization tests for today's behaviour: startup routing (signed in, signed out, guest), sign-in/out, registration and verification, tab state and back stack, admin and guest gating, notification targets, wizard discard prompts | Tests pass on current code |
| 1 ✅ | `MaterialApp.router`, splash/welcome/home/login routes and the redirect policy (sign-out and expired sessions return to Welcome; signed-in accounts skip the signed-out screens and continue to `from`); manual `pushAndRemoveUntil` removed from auth flows | Step 0 tests unchanged, plus policy and session-expiry tests; startup timing on the Galaxy A10s |
| 2 ✅ | Browse and account routes as children of home: `/properties/:id` (+`/auctions`), `/lodgings/:id`, `/auctions`, `/auctions/:id`, `/bookings/:id` (+`/chat`), `/chats/:id`, `/notifications`, `/saved`. Bookings load by ID (`BookingDetailLoader`), and objects passed as `extra` are only initial data. Links arriving before session restore wait on splash; account pages send signed-out users to sign in and back. Notification targets for these kinds open by path. | Router policy and link tests; 788 Flutter tests |
| 3 ✅ | Owner (`/owner`, `/owner/properties/...` new/edit/rooms/boost/promotions/auction), host (`/host/lodgings/...` new/edit/rooms, `/host/reservations`), marketplace (`/marketplace/verification`, `catalog`, `subscriptions`, `billing`, `statistics`, `listing-selection`, `organizations/:id/members`), `/bookings`, `/profile/edit`, `/compare`, `/lodgings/map`. Edit pages take the record as `extra` and otherwise load it by ID (`PropertyRecordLoader`, `LodgingRecordLoader`). Organization pickers that return a value stay pushed directly. | 791 Flutter tests; tests that represent signed-in owners now sign in explicitly |
| 4 ✅ | `/admin`, `/admin/review?property=&lodging=`, `/admin/deletions`, `/admin/properties`, `/admin/lodgings`, `/admin/users`, `/admin/moderation-logs`. Non-staff accounts opening them go home; admin screens keep their own access check. Every notification target now opens by path. | Admin tests (including role revocation and non-staff access); 792 Flutter tests |
| 5 ✅ | Tab shell: a `StatefulShellRoute.indexedStack` with branches `/`, `/lodgings`, `/auctions` and `/profile`. `MainScreen` is now only the bottom bar. Lodging and auction details live under their tabs, and every detail page opens on the root navigator so it still covers the bar. Guests tapping Profile still get sign-in pushed on top, then continue to their profile. **Zero import cycles** in `lib/`, enforced by the architecture guard. | Full suite; app-level tests for tab state, links over the right tab, and guest sign-in to Profile |

## Notes from steps 1–2

- **Startup (step 1, release build, Galaxy A10s, 5 cold launches):** launches 2–5 took 1,143–1,359 ms against 1,051–1,167 ms before the router; the first launch after install took 2,608 ms against 2,272 ms. The Dart time to the first destination frame rose from about 430–590 ms to 530–710 ms, so the router adds roughly 0.1 s on this phone. It stays well under the 5 s goal; a later step can look at trimming it.
- **Device check (step 2, Galaxy A10s, release build):** `adb shell am start -a android.intent.action.VIEW -d brokerapp://open/properties/<id>` opened the staging property from a cold start and while running; back returned to the Properties tab. The first attempt landed on home: links reach the router with their scheme and host, so only the path and query are now carried forward (unit-tested). Link delivery is also enabled explicitly (`flutter_deeplinking_enabled` on Android, `FlutterDeepLinkingEnabled` on iOS; iOS is configured but not device-tested).
- **Link format:** `go_router` matches the path of an incoming link and ignores its host, so links use the route path directly: `brokerapp://open/properties/<id>`, `brokerapp://open/bookings/<id>`, and so on.
- **Room details** stay a pushed page from the lodging screen: the room screen takes a booking callback from its lodging, so it is not an independent destination.
- **Step 3 result:** only one presentation import cycle remains (Welcome, main tabs and Profile), which step 5 removes with the tab shell. The catalogue/subscriptions cycle is gone.
- **Step 5 behaviour change:** "Auctions" shortcuts on the home and profile screens now switch to the Auctions tab instead of opening a separate auctions page with a back button.
- **Behaviour change:** after sign-out or session expiry the app returns to Welcome, so screens no longer show their own signed-out messages in that situation (one booking test was updated accordingly).

## Risks and how they are handled

- **Back-button behaviour changes.** Covered by step 0 tests for system back, app bar back and tab switching before anything moves.
- **Startup regression.** The router waits for session restoration exactly as the splash screen does now; startup is re-measured with `tool/measure_startup.ps1` after step 1.
- **Redirect loops or double navigation.** The redirect is a pure function of (location, auth state, staff access) and gets unit tests of its own.
- **Lost initial data.** ID-based routes load through repositories, with `extra` used only to avoid a loading flash; deep links get the same screen.
- **Scope creep.** No visual redesign and no backend changes are part of this work.

## Decisions needed from the owner

1. **Approve the approach**: `go_router` with a single route table, migrated in the five steps above.
2. **Links now or later**: enable `brokerapp://` links in step 2 (recommended, since the scheme is already registered), and treat HTTPS app links as a later step that needs a domain and hosted verification files.
3. **Return after sign-in**: after signing in from a protected link, should the app open that page (recommended) or always go to the home tab?
