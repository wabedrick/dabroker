# Flutter browsing performance

This is the first Flutter performance refinement stage. It covers the Properties header/feed and the shared browse-card photo carousel. Backend ranking, filters, auctions, owner actions, and listing data remain unchanged.

The header selects filter and administration-access values instead of observing the entire feed. Feed/map consumers update independently. Stable sliver keys preserve a listing's carousel when results reorder. No-op favourite changes publish no state. The shared carousel uses a disposed `ValueNotifier` for its counter, resets only when gallery URLs change, and sizes image decoding to physical slot width in 128-pixel buckets, capped at 2048 pixels.

## Repeatable device measurement

From `mobile_app/broker_app`, run on a physical Android phone:

```powershell
flutter run --profile --no-enable-impeller -t tool/profile_property_browse.dart -d <device-id> --dart-define=PROFILE_LABEL=baseline
```

The fixture uses the real Properties screen, 60 anonymous local listings and generated 2400 × 1800 images served over device loopback. It never contacts the hosted API, reads account credentials, or writes marketplace data. Keep the phone unlocked with the app visible. It installs a test entry point in the app package; rebuild/reinstall the normal entry point afterward. Do not uninstall an existing installation to resolve signing conflicts.

Restore the normal app against the hosted backend with:

```powershell
flutter run -t lib/main.dart -d <device-id> --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dabroker-staging.duckdns.org/api/v1
```

After warm-up it runs two identical scroll passes with favourite-state updates. The `BROWSE_PROFILE` log records build/raster p95, frames exceeding a 16 ms build or raster budget, and final image-cache bytes. Capture a baseline before editing and repeat with `PROFILE_LABEL=refined` after editing. Retain the device, screen density, renderer, temperature and workload across both runs. These are controlled fixture results, not measurements of live network latency or production conversion.

The SM A107F encountered a native raster-thread crash during the offscreen fixture-image setup with Impeller/OpenGLES. Use the same `--no-enable-impeller` setting for both comparison runs on this phone. This is a profiling launch option; this stage does not change the app's default renderer. Discard interrupted or backgrounded runs and do not compare results across renderers.

For diagnosis, open the DevTools link printed by `flutter run`, record Performance while reproducing the issue, and inspect build/layout/raster time. Turn on widget rebuild tracking for diagnosis only; disable it for timing comparisons. Also check the real feed with large galleries, slow connections, larger text, both themes and repeated navigation. A passing widget test does not establish a frame-rate guarantee.

## Device sample: 12 December 2026

SM A107F, Android 10, ARMv7, profile mode, Skia (`--no-enable-impeller`), matching icon tree-shaking disabled. Baseline application code: `ac6e3ad`; refined application code: this stage. Both used the same timed fixture workload; the refined fixture additionally renders an initialization frame before generating its sample image, outside the timed workload.

| Measurement | Baseline | Refined |
|---|---:|---:|
| Recorded frames | 482 | 481 |
| UI build p95 | 21.415 ms | 15.266 ms |
| Raster p95 | 14.329 ms | 14.148 ms |
| Frames with build or raster above 16 ms | 57 (11.8%) | 35 (7.3%) |
| Final decoded image-cache bytes | 6,000,000 | 17,694,720 |

This is one paired sample, not a guaranteed frame rate. Some frames remain above budget. Final image-cache totals are **not comparable as memory savings**: the baseline held two 1000 × 750 images, while the refined run held ten 768 × 576 images. A single decoded 4:3 thumbnail on this phone uses 1,769,472 bytes at the refined size versus 3,000,000 bytes at the old size; total application memory also depends on loaded image count and other allocations. Interrupted Impeller runs were excluded.

Raw device measurement lines and the refined VM timeline were retained locally under `.dart_tool/browse_device_measurements.log` and `.dart_tool/browse_refined_timeline.json`. They are ignored build artifacts. Continue profiling real photos and cold/warm caches before claiming device-wide 60 fps or reduced total app memory.

## Regression checks

```powershell
flutter test test/features/browse test/features/properties test/features/marketplace
```

The focused tests check that favourite changes preserve the header widget, image decode size follows physical display width, swipes only update the counter, and replacing gallery content resets its page. Existing browse tests cover location, filters, themes, larger text and saved-listing interactions.

No backend deployment or database migration is needed for this stage. Distribute a rebuilt Flutter app after review.

## Lodgings browsing (stage 2)

The Lodgings header observes a value-equal projection of search settings, independently of feed items, loading flags and quote responses. The two pinned headers have repaint boundaries so the feed can repaint independently. Returning to the screen retains existing cards while page one revalidates availability/pricing for the selected dates and guests. Applying different filters still clears the previous query's cards. The initial empty load shows skeletons.

Visible lodging cards keep their gallery state when reordered. Incoming pages merge by stay ID, retaining result order and replacing overlapping records with the latest server values. Failed pagination stops automatic scroll retries and offers **Retry loading stays** beside existing results. This retries the failed next page; a failed initial load or refresh retries page one. Repeated taps while a request is in progress create no additional retry. Query filters and stale-request generation guards apply to every retry. Pagination errors use the inline feedback so a snackbar does not cover its button; refresh errors retain snackbar feedback.

The existing benchmark supports a separate Lodgings scenario:

```powershell
flutter run --profile --no-enable-impeller -t tool/profile_property_browse.dart -d <device-id> --dart-define=PROFILE_SCREEN=lodgings --dart-define=PROFILE_LABEL=lodgings_baseline
```

Repeat after refinement with `PROFILE_LABEL=lodgings_refined`. It uses 60 local fixture stays and requests a refresh before each of 40 scroll steps. This intentionally stresses feed/header updates; it does not simulate typical refresh frequency or hosted API latency. Compare Lodgings runs with each other, rather than with the earlier Properties favourite-update scenario. The default scenario remains Properties.

Validation covers header stability during quote updates, retained cards during re-entry, page-specific and repeated-tap retries with dates/guests/type/budget, overlapping pages, late failed requests, and gallery identity. Across the Lodgings, browse, Properties and marketplace directories, 108 distinct tests passed: the full initial 107-test run plus the additional retry test, with all 45 Lodgings/browse tests rechecked after the final edits. Static analysis reported three existing Material import deprecation notices and no errors or warnings. Backend code, booking rules, prices and database schemas are unchanged.

### Lodgings device measurements: 12 December 2026

Same SM A107F, Android 10, ARMv7, Skia profile launch and icon settings as above. Baseline application code was `7af0a55` with the Lodgings fixture option added. The final implementation includes header repaint isolation. Two baseline runs and two final runs were recorded; these are small controlled samples, not a guarantee for real inventory or network conditions.

| Run | Frames | UI build p95 | Raster p95 | Frames above 16 ms in either phase |
|---|---:|---:|---:|---:|
| Baseline 1 | 541 | 30.231 ms | 12.980 ms | 95 (17.6%) |
| Baseline 2 | 557 | 25.361 ms | 11.994 ms | 87 (15.6%) |
| Final 1 | 533 | 11.934 ms | 13.593 ms | 10 (1.9%) |
| Final 2 | 547 | 14.808 ms | 14.402 ms | 36 (6.6%) |

UI build cost and budget misses decreased in both final runs. Raster p95 increased relative to the baseline, but remained below the 16 ms phase target in the final samples. Occasional slow frames remain; do not claim universal 60 fps or a reduction in raster time. All four runs ended with 17,694,720 bytes of decoded image cache, so this stage does not claim additional image-memory savings over stage 1.

Raw lines are retained in `.dart_tool/lodgings_measurements.log`. Final runs have the recorded label `lodgings_paint_candidate`; earlier exploratory runs without paint isolation have the label `lodgings_refined` and are not the final table entries. Baseline and final VM traces are saved locally as `.dart_tool/lodgings_baseline_timeline.json` and `.dart_tool/lodgings_final_timeline.json`. These are ignored artifacts. The updated normal debug app was rebuilt against the hosted staging backend for restoration after profiling.

## Search, filters and location (stage 3)

Properties and Lodgings retain confirmation-based search: typing, selecting dates/guests and editing filters do not issue listing requests. Ordinary typing now updates the text field without rebuilding the rest of the search draft. Coordinate/error changes still update the appropriate controls. Price drafts are parsed once on Apply, using the same validation on both screens. Empty bounds remain optional; grouped amounts such as `150,000.50` retain their numeric value. Invalid grouping, negative/nonfinite amounts and reversed ranges show local feedback without an API request. No currency conversion is performed.

**Clear Filters** changes the open filter draft on both screens; Apply commits it and closing discards it. The separate **Reset search and filters** action still commits a complete reset. Local filter clearing preserves the destination and stay dates/guests. Properties clears the fields displayed in its richer filter panel; Lodgings clears its price/currency fields.

Each header location button observes its destination independently of loading state. If the destination changes while GPS is pending, its old result is ignored, including a change away and back before the next frame. Budget/type/date/guest changes alone remain compatible with the lookup and are preserved when it succeeds. Resetting the complete search abandons pending location state. Native lookups may still finish; this does not claim cancellation of OS work.

Search sheets can be dismissed during GPS/geocoding. Late responses cannot navigate, apply filters or save cancelled history. Area results must have valid coordinates, and timeout/error feedback allows an explicit keyword retry. Reopened named areas retain their mode and coordinates without another lookup. Search and map picking share the existing free native geocoder through a small provider; the picker retains its previous exported provider symbol, and the sheet remains usable standalone via an optional callback. Recent-history writes remain best effort and no longer delay navigation. Stay dates and the 1–1000 guest range follow the existing browse API rules.

All 174 affected tests passed across core, browse, Lodgings, Properties and marketplace suites. After final lifecycle/lint cleanup, all 101 core/browse checks passed again. Original search coverage is retained alongside separate regression tests. Static analysis has no errors or warnings, with nine existing Material import deprecation notices. Android profile and normal debug builds were checked. This stage needs an updated Flutter app; no backend deployment, migration or new credentials are required.

### Search typing device sample: 12 December 2026

```powershell
flutter run --profile --no-enable-impeller -t tool/profile_property_browse.dart -d <device-id> --dart-define=PROFILE_SCREEN=search --dart-define=PROFILE_LABEL=search_final
```

The search fixture lives under `test/support/profile_marketplace_search.dart` so its memory-only preferences stay test code. It never reads/writes real search history or calls the backend/geocoder/GPS. It performs 36 programmatic text changes with dates and guests selected, after warm-up. It counts replacements of an unchanged mode chip as a proxy for rebuilding unrelated draft controls. Native keyboard/IME behavior, real geocoding latency and live backend latency are excluded.

Same SM A107F/Android 10/ARMv7, Skia profile launch and icon settings. Baseline application code was `941140c` plus the fixture. One visible baseline/final pair was recorded; a locked-phone run with zero frames was discarded.

| Measurement | Baseline | Final |
|---|---:|---:|
| Input changes | 36 | 36 |
| Unchanged mode-chip replacements | 36 | 0 |
| Recorded frames | 45 | 45 |
| UI build p95 | 19.995 ms | 7.530 ms |
| Raster p95 | 6.287 ms | 6.853 ms |

This supports reduced unrelated rebuild work in the controlled typing scenario. It does not establish a universal frame-rate, keyboard-latency or raster-time improvement. Raw lines and VM traces are retained locally as `.dart_tool/search_measurements.log`, `.dart_tool/search_baseline_timeline.json` and `.dart_tool/search_final_timeline.json`. The profiling launch flag does not change the app's default renderer. Reinstall the normal app after running the fixture, using the restoration command above.

## Detail screens (stage 4)

Property and Lodging detail galleries now update only their photo counters when swiping. Full-screen swipes synchronize the inline selection, including system-back dismissal. Equivalent photo lists retain their position; replaced galleries reset safely. Inline images decode to the physical display width in 128-pixel buckets (maximum 1600), while full-screen images retain at least 1600 pixels for zoom (maximum 2560). Empty/loading/error placeholders can scroll on short screens with large text. Room thumbnails also decode to their physical slot, capped at their previous 1000-pixel limit.

Cached details remain usable while refreshing, with a slim progress indicator. First-load and error states retain back navigation. Detail requests use generation checks so older responses cannot overwrite newer details or an availability update. Availability and contact-sheet callbacks check mounted state after asynchronous work. Property saved-listing changes rebuild their controls independently of the detail content; repeated contact/booking taps are guarded. Existing auctions, owner menus, room details, inquiry, availability, rating and booking rules remain in place.

Lodging rooms use a lazy SliverList inside the existing pull-to-refresh detail page, constrained to 800 logical pixels on wide displays. Sections before and after the rooms retain their existing content. A 100-room widget fixture verifies that only nearby cards are built.

The focused detail suite contains 22 passing tests, covering themes, text scaling, gallery sizing/selection, cached loading, stale responses/disposal, lazy inventory, management actions, reservation layout and booking behavior. All 268 Flutter tests passed. Final static analysis reports no errors or warnings, with seven Material import deprecation notices. The physical-device comparison is recorded below. These Flutter changes do not need a backend migration or deployment.

### Detail gallery device sample: 12 December 2026

```powershell
flutter run --profile --no-enable-impeller -t tool/profile_property_browse.dart -d <device-id> --dart-define=PROFILE_SCREEN=details --dart-define=PROFILE_LABEL=details_final
```

Same SM A107F, Android 10, ARMv7 and Skia renderer used in earlier stages. Baseline application code was `492170f` plus the shared gallery fixture. Both APKs used `--no-tree-shake-icons`. The fixture serves eight generated 2400 × 1800 images locally, warms up, then animates two passes through the gallery. It counts PageView widget replacements separately from frame timings. No real listings, account data, backend requests or fullscreen zoom are involved.

| Run | Frames | Pager replacements | UI build p95 | Raster p95 | Decoded image cache (8 images) |
|---|---:|---:|---:|---:|---:|
| Initial baseline | 166 | 14 | 6.609 ms | 12.917 ms | 61,440,000 bytes |
| Latest visible baseline | 169 | 14 | 4.421 ms | 5.975 ms | 61,440,000 bytes |
| Final | 169 | 0 | 4.954 ms | 8.630 ms | 14,155,776 bytes |

The final sample used about 77% less decoded preview-image cache for the same image count and removed the repeated pager replacement. The latest baseline had zero frames above 16 ms in either phase; the final had one. Timings vary and do not establish faster frame times or universal 60 fps. Fullscreen zoom intentionally keeps a higher-resolution image; preview and fullscreen variants may coexist, so this is not a total-app memory claim. The phone required renewed USB debugging authorization between runs.

Raw measurements and traces are retained locally under ignored `.dart_tool/details_baseline_metrics.log`, `details_measurements.log`, `details_baseline_timeline.json` and `details_final_timeline.json`. The baseline trace belongs to the initial baseline sample. Android profile packaging passed; the normal hosted-staging app is rebuilt separately after profiling.

Manual follow-up: swipe photos and open/close fullscreen using both Close and system Back; check pinch zoom; refresh cached details with slow/offline connectivity and retry; scroll a lodging with many rooms and open a specific room; verify guest sign-in, owner menus, favorites, contact, auctions and booking for the appropriate roles. Repeat on light/dark themes and large text. No server configuration changes are required.

## Maps and location (stage 5)

The owner location picker scopes manual-panning updates to its confirmation area. A moved pin can be confirmed immediately while an older GPS/place lookup finishes. Request generations prevent stale results from replacing the pin or clearing a newer request's busy state. The footer is bounded and scrollable for short screens and large text. Browse-map zoom controls expose the existing viewport search, external filter changes refit unchanged pins, coincident-listing sheets create rows lazily and avoid duplicate opens, and 64-logical-pixel preview thumbnails use bounded physical decode dimensions. The Lodgings map location button observes destination changes consistently with the browse header.

All 78 affected map/GPS/browse tests passed; the eight new map cases passed again after preserving thumbnail aspect ratio with a width-only decode bound. Final analysis has no errors or warnings, with five Material import deprecation notices. Android profile packaging passed after retrying one Gradle TimeoutException; no source or dependency changes were needed for that retry. The normal hosted-staging app is rebuilt separately for restoration. No backend migration or deployment is required. Functional scope and the remaining live-device checklist are in [the map audit](map_audit.md).

### Picker device sample: 12 December 2026

```powershell
flutter run --profile --no-enable-impeller -t tool/profile_map_picker.dart -d <device-id> --dart-define=PROFILE_LABEL=map_final
```

SM A107F, Android 10, ARMv7, Skia and identical `--no-tree-shake-icons` settings. Baseline application code was `aeae47b` plus the picker fixture. It starts with a valid pin and in-memory tiles, warms up for eight seconds, then performs 60 controlled camera moves and manual-position callbacks. It makes no GPS/geocoding, public tile or backend requests. The fixture counts FlutterMap widget replacements, rather than claiming that internal map layout/paint work disappears.

| Measurement | Baseline | Final |
|---|---:|---:|
| Controlled moves | 60 | 60 |
| Map widget replacements | 60 | 0 |
| Frames | 69 | 68 |
| UI build p95 | 11.570 ms | 3.988 ms |
| Raster p95 | 17.499 ms | 5.302 ms |
| Frames over 16 ms in either phase | 4 | 0 |

This single pair supports reduced surrounding-widget rebuild work and lower frame costs in the controlled picker scenario. It does not guarantee frame rate on real basemaps, network conditions, large inventories, or other devices. Real GPS permissions/settings, native geocoding, public tile connectivity and external directions-app launch remain manual checks. Baseline/final raw measurements and VM traces are saved locally under ignored `.dart_tool/map_baseline_metrics.log`, `map_measurements.log`, `map_baseline_timeline.json` and `map_final_timeline.json`. Reinstall the normal app after running the fixture, as described above; the benchmark renderer flag does not change the app's default renderer.
