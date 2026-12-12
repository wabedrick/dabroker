# Properties browsing performance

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
