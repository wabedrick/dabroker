# Physical-device performance validation — 16 December 2026 (Impeller)

## What changed in the method

- **Renderer:** the phone's default Impeller/OpenGL ES backend (`Using the Impeller rendering backend (OpenGLES)`), which is what users get. The 14 December runs forced Skia, so numbers are not directly comparable.
- **Fixture photo:** generated on the CPU. GPU readback (`Picture.toImage`) intermittently hung on this phone's driver during fixture setup.
- **Coverage:** 34 flows instead of 19. The new flows are the main tab shell, profile, notifications, saved listings, owner dashboard, owner properties, host lodgings, auction list, owner inquiries, booking detail, compare, both listing wizards, edit profile and forgot password. Fixtures cover every request; the final runs report no unsupported requests and zero Flutter errors.
- **Options:** `PROFILE_ONLY=a,b` runs selected flows, and `PROFILE_REPEAT=2` adds warm `_r2` passes. Each run also prints a `FLOW_LAYERS` census of render objects that force offscreen passes. `PROFILE_BUILDS=true` adds per-widget build events for attribution (with overhead; compare only like with like).

## Findings

**Forms rebuilt every field on each keystroke.** Flutter's `Form` calls `setState` whenever any field changes, and every field depends on it. Per-widget build traces showed 2–6 `EditableText` subtrees rebuilding in each slow typing frame. `FieldScope` (`lib/core/validation/field_scope.dart`) validates a group of fields without that rebuild and keeps field-level autovalidation. Cross-field checks (password confirmation) re-validate explicitly.

| Flow (Impeller, warm pass) | UI p95 before | UI p95 after | Over budget before → after |
|---|---:|---:|---:|
| Registration, light | 22.8 ms | 12.1 ms | 80 → 14 |
| Registration, dark | 22.7 ms | 11.1 ms | 77 → 13 |
| Edit profile | 17.2 ms | 9.1 ms | 4 → 0 |
| Room editor dialog | 25.6 ms | 24.1 ms | 12 → 6 |
| Add property wizard | 20.5 ms | 12.2 ms | 18 → 5 |
| Add lodging wizard | 15.6 ms | 8.6 ms | 9 → 5 |

**Wizard behaviour change (approved by the owner).** The add-property and add-lodging steps previously set `autovalidateMode` on the whole `Form`, so editing any field flagged every empty required field on that step. Each field now validates itself once the user edits it. Pressing Next or Save still checks every field on the step and shows all errors. Latitude and longitude are re-checked together because each depends on the other.

The room editor's remaining slow frames come from opening the dialog and the keyboard animation, spread across framework widgets with no app-level hotspot.

**First-flow raster cost is engine warm-up, not image fades.** Whichever image-heavy list runs first after launch encodes about 4–5 render passes per frame (raster p95 26–30 ms). The same list run later encodes 1 (about 14–17 ms). Removing `CachedNetworkImage`'s cross-fade was A/B tested and showed no benefit once run order was controlled, so it was not adopted. The extra passes coincide with first-time glyph-atlas and texture work in Impeller. In normal use this affects the first scroll after a cold start.

**Steady state.** Warm passes of properties, lodgings, details, rooms, search, messaging, bookings, auctions, profile, notifications, dashboards and lists stay within about 8–14 ms raster p95, with single-digit frames over budget. Light-mode landing (first flow) has a one-off 44 ms raster p95 that falls to about 17.6 ms on repeat.

## Remaining screens (17 December 2026)

Fourteen more flows were added and measured: Activity, host reservations, owner statistics, billing history, subscriptions, organizations, create auction, reset password, and the admin dashboard, property queue, lodging queue, users, moderation logs and review. All met the 16.7 ms p95 phase target with 0–6 frames over budget, except the **admin property queue**. Its 50 px thumbnails used `Image.network` without a decode size, so every photo was decoded at full resolution and scaled down by the GPU each frame. They now decode at twice the box width (which still fills the square crop for photos up to 2:1). Warm-pass raster p95 fell from 22.8 to 15.1 ms and frames over budget from 70 to 3. The compare screen's cover photos now decode at display width too (decoded cache about 0.2 MB). Every network image in the app now has a decode size.



- Room editor dialog opening and keyboard animation (about 6–12 slow frames once per open).
- First-scroll warm-up after cold start (engine-level; possible mitigations need separate measurement).

# Physical-device performance validation — 14 December 2026

## Device and method

Samsung SM-A107F (Galaxy A10s), Android 10, ARMv7, 720 × 1520 physical pixels, density 280. Measurements use Flutter profile mode and the Skia renderer (`--no-enable-impeller`), matching earlier tests on this device. This launch setting does not change the normal app's default renderer. The phone was awake, connected over USB and warm (about 42 °C during the baseline and 43 °C during the final run); temperature and charging can affect results.

`tool/profile_app_flows.dart` runs actual application widgets with synthetic accounts and intercepted API responses. Preferences are memory-only, and no real account, registration, email, booking, message or bid is submitted. Photos are generated 2400 × 1800 PNGs served inside the phone over loopback. Native keyboard focus and layout changes are included, but text is entered through controllers: these measurements do not establish native keystroke latency, real SMTP delivery or hosted API latency.

Each scenario records mount, a two-second settling period, the documented interaction and a one-second finishing period. Flutter `FrameTiming` records UI build and raster phases separately. Values are p95 milliseconds; a budget miss is a frame where either phase exceeds 16.667 ms. These are sampled workloads, not a universal frame-rate guarantee. Decoded image cache is a cumulative end-of-scenario snapshot, not peak process memory or proof about leaks. Warm caches, shaders and scenario order affect comparisons.

The baseline APK was built from application commit `bbfd0d9` (including the existing Land tab) plus the isolated harness, before the rendering changes in this task. APK SHA-256: `F2E811DB22EB16380C2890F821DF357EF91D2A7D5AA8B94F770D445322899480`. Two auxiliary baseline requests (promoted listings and notification counters) had no fixture response; those returned no content and were supplied explicitly in the final harness. Do not treat browse differences as a controlled before/after optimization comparison.

## Coverage

- Landing page: entrance animations, navigation to sign-in, keyboard opening and back navigation, in both themes.
- Login: typing, button readiness, simulated submission and navigation to email verification, in both themes.
- Registration: required fields, optional phone left empty, duplicate-email feedback and retry to verification, in both themes.
- Email verification: six fields, invalid-code feedback and simulated resend, in both themes.
- Properties and Lodgings: two scrolling passes through 60 listings.
- Property details: gallery swipes and page scrolling.
- Lodging rooms: scrolling a lodging containing 60 room types.
- Room details: eight photos, gallery swipes and information scrolling.
- Manage Rooms: scrolling 60 room types. The final run additionally edits and saves a synthetic UGX room.
- Search: destination typing and draft scrolling; no geocoding or GPS request.
- Messaging: scrolling 150 synthetic messages and composing an unsent draft.
- Bookings: scrolling 60 synthetic bookings.
- Auctions: gallery, countdown, private outcome and scrolling 50 synthetic bids; no live bid submission.

## Corrections made from the baseline

Registration rebuilt its whole form while typing. Login shared the same pattern. Submit buttons now listen to the controllers independently, and the email expression is cached. Required-field validation, optional-phone validation, duplicate-submission protection and button highlighting remain intact.

Room details used full-resolution images and rebuilt the page for each carousel selection. They now use the existing shared gallery with bounded preview decoding and a scoped photo counter. Room names, nightly prices, capacity, bed/type, description, features and booking actions remain available. Facts wrap on narrow screens and with enlarged text. Room-management thumbnails also decode to their display width rather than the original photo dimensions.

The room editor also hard-coded USD on save. It now preserves the existing room currency, or uses the lodging currency for a new/unspecified room, with UGX as the fallback. Its controllers are disposed, repeated saves are guarded, and a late image-picker result cannot update a disposed dialog.

## Recorded results

All 19 final scenarios recorded visible frames, completed their scripted actions and reported zero Flutter errors. The final fixture reported no unsupported requests. VM traces were captured for all 19 scenarios.

| Scenario | Frames | UI p95 (ms) | Raster p95 (ms) | Budget misses |
|---|---:|---:|---:|---:|
| landing_light | 144 | 15.129 | 32.916 | 19 |
| login_light | 148 | 12.668 | 17.200 | 9 |
| registration_light | 273 | 23.103 | 16.736 | 73 |
| verification_light | 143 | 9.114 | 11.471 | 5 |
| landing_dark | 167 | 10.285 | 14.077 | 4 |
| login_dark | 147 | 11.708 | 11.045 | 2 |
| registration_dark | 263 | 24.600 | 17.428 | 88 |
| verification_dark | 150 | 9.717 | 14.320 | 6 |
| properties | 355 | 8.147 | 14.211 | 15 |
| lodgings | 280 | 7.319 | 13.623 | 8 |
| property_details | 329 | 3.271 | 9.455 | 5 |
| lodging_rooms | 607 | 2.516 | 11.668 | 5 |
| room_details | 256 | 3.356 | 6.508 | 1 |
| manage_rooms | 283 | 6.360 | 10.877 | 6 |
| search | 69 | 10.212 | 11.420 | 0 |
| messaging | 346 | 5.796 | 7.362 | 4 |
| bookings | 289 | 4.147 | 12.223 | 4 |
| auctions | 340 | 2.976 | 5.233 | 1 |
| room_editor | 57 | 25.844 | 19.394 | 13 |

Registration remains above the p95 UI budget (23.103 ms light, 24.600 ms dark), compared with 31.257 ms and 26.045 ms in the baseline. The room editor also misses the target (25.844 ms UI, 19.394 ms raster); it was added in the final run, so no baseline comparison is available. Light-mode login raster p95 is 17.200 ms, and the light landing page has a 32.9 ms raster p95 spike. The other scenarios meet the p95 phase target in this sample, but occasional slow frames remain. This is not a universal 60 fps pass.

A targeted repeat with the same final APK recorded 133 landing frames at 12.259/21.268 ms UI/raster p95, and 149 login frames at 12.401/16.931 ms. Both completed without Flutter errors or failed actions, and two additional VM traces were captured. The light landing and login raster misses therefore remain follow-up items; do not discard the slower full-run values or describe them as resolved.

Room detail p95 changed from 7.413/16.690 ms UI/raster to 3.356/6.508 ms. Its end-of-scenario decoded cache snapshot changed from 103,680,000 to 40,697,856 bytes; management changed from 103,680,000 to 14,155,776 bytes. Cache reuse and eviction vary across the sequence, so these are observed snapshots, not isolated peak-memory savings. Process RSS did not consistently fall; no total-memory reduction or leak-free claim is made.

The next tuning pass should isolate landing-page entrance animations, and separate form mount, keyboard animation, typing, validation and submission into individual trace windows before making more changes. Real backend latency, email delivery, GPS/maps, native keystroke latency and endurance/memory-leak testing remain separate checks. The landing fixture excludes normal app bootstrap (Firebase initialization, secure-storage/session restoration and hosted data loading); full cold-start time is not established here.

Validation: 53 focused authentication/lodging/detail tests passed, followed by the additional bounded-thumbnail regression (54 distinct checks). The UGX currency test was first observed failing with USD, then passed after the correction. Targeted analysis has no errors or warnings and eight informational Material import deprecations. Profile and normal hosted-backend debug Android builds succeeded; the capture script parsed without errors and executed successfully on the device recordings.

The normal hosted-staging app was reinstalled without clearing data or uninstalling it. The installed APK SHA-256 matched the local debug build, whose kernel contains the final login, registration, room-detail and room-management sources. After the user unlocked the phone, DaBroker was confirmed in the foreground with its process running. An initial Android launch-wait while the screen was locked was discarded; it is not startup timing evidence. The original USB stay-awake setting (0) was restored.

## Reproducing the recording

From `mobile_app/broker_app`, build first:

```powershell
flutter build apk --profile --no-tree-shake-icons --target-platform android-arm -t tool/profile_app_flows.dart
Set-Content .dart_tool/device_suite_run.log ''
```

Start this in a separate terminal before launching the app; it captures VM timeline events into ignored files without printing the local VM service URL:

```powershell
./tool/capture_app_profile.ps1 -Label sample
```

Launch the compiled binary and keep the unlocked phone on DaBroker:

```powershell
flutter run --profile --no-enable-impeller --use-application-binary=build/app/outputs/flutter-apk/app-profile.apk -t tool/profile_app_flows.dart -d <device-id> *> .dart_tool/device_suite_run.log
```

Stop other Flutter runs before measuring. A scenario with no visible frames, an exception or a failed scripted action is not a pass. Check the final `FLOW_DONE` line for unsupported fixture requests. Results are written as `FLOW_PROFILE` JSON lines. Timeline files have a root `traceEvents` array and can be opened with compatible Chrome-trace tools.

Local artifacts are ignored under `.dart_tool`: `device_suite_baseline.log`, `device_baseline_metrics.json`, `device_baseline_profile.apk`, `device_baseline_*_timeline.json`, `device_suite_final.log`, `device_final_metrics.json`, `device_final_*_timeline.json`, `device_suite_repeat.log`, `device_repeat_metrics.json` and `device_repeat_*_timeline.json`. Do not publish raw device logs or VM service URLs. The capture helper supports `-StopAfterScenarios 2` for a short landing/login repeat.

These are Flutter changes and require an updated app; they introduce no backend migration or deployment. The normal hosted-backend app must be restored after using the harness, without clearing app data or uninstalling it.
