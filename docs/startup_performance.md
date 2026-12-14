# Startup performance and presentation

## Changes

- Removed the fixed 2.5-second splash delay. Session restoration starts immediately, and the destination opens as soon as it finishes, without an extra route transition.
- Load local configuration, preferences and the application directory concurrently. Firebase initialization and notification permission/token setup begin after the destination's first frame. Notification setup failures do not interrupt navigation.
- Replaced the bouncing logo and staggered promotional text with a compact mark, DaBroker wordmark, quiet progress indicator and theme-aware background. The waiting/error content scrolls for larger text and small screens. Unexpected session restoration errors offer a retry without clearing account data.
- Android 11 and earlier now disable the icon-only starting preview. The native window background is a plain matching color, and Flutter supplies the DaBroker loading screen followed by the welcome page (or home for a saved session). Android 12+ keeps its system-managed splash through explicit system splash resources. Native colors follow the system theme until Flutter can read the saved app theme.
- Bundle the existing DM Sans and DM Serif Display fonts and disable runtime font fetching in the normal app entry point. Five font files add 245,620 bytes, plus about 9 KB of license text. The font SHA-256 hashes were checked against the installed `google_fonts` descriptors. Their SIL Open Font License notices are in `assets/fonts/`.

## Physical-device measurements

Samsung Android 10 / ARMv7, normal app entry point and hosted staging API. Each run force-stops the process and launches the main activity with the launcher intent. The same account data is retained, with no uninstall, clear-data or logout. All three samples in each batch include the first launch after installing that batch's APK.

| Batch (ms) | Launch 1 | Launch 2 | Launch 3 | Median |
|---|---:|---:|---:|---:|
| Initial baseline | 6949.9 | 5858.0 | 5582.1 | 5858.0 |
| First optimization | 4855.6 | 3424.6 | 3826.6 | 3826.6 |
| Final Dart flow | 4002.1 | 3169.3 | 3615.7 | 3615.7 |
| Native bitmap compatibility fix | 5859.7 | 4390.6 | 4286.7 | 4390.6 |
| Baseline repeat, builds stopped | 6729.6 | 6004.3 | 6264.4 | 6264.4 |
| Final repeat, builds stopped | 3554.1 | 3020.3 | 3022.0 | 3022.0 |

In the paired repeat with all app builds finished, the final median is **3,242.4 ms shorter (51.8%)** than the baseline. First optimization removed the fixed wait, parallelized local setup, deferred notifications until the first Flutter frame and bundled fonts. Final optimization moved notification initialization until after the destination frame, avoiding competition with session restoration. The native compatibility fix makes pre-Android-12 bitmap backgrounds reference a raster resource rather than an adaptive-icon XML resource. The earlier batches overlapped host build work; the slower native-fix batch prompted the paired repeat. All samples are retained above. Do not attribute differences between optimized batches entirely to individual changes: phone activity, load, temperature and cache state can affect timings.

Android's separate `am start -W` first-display `TotalTime` values in the paired repeat were 4129/3321/3604 ms before, and 3069/2696/2719 ms after. Those are not the destination-ready times: the old app could display its splash and still be deliberately waiting.

The headline metric uses a device epoch timestamp immediately before `am start`, ending at a log marker after the destination frame's framework work completes. It approximates tapping the launcher icon, excluding launcher gesture/animation overhead. It measures the initial app interface, not completion of hosted property data, map tiles or remote images. Raster presentation can finish after the framework marker. This is a small profile-mode sample on one device, with retained OS/file caches; it is not a first-install, reboot, warm-resume, iOS, release-build or universal timing guarantee. It does not establish scrolling frame-rate or memory-leak performance.

These measurements predate the follow-up removal of the icon-only preview. Disabling the preview changes the presentation while the engine starts; it is not a claim of another startup speed improvement. On Android 11 and earlier, the launcher or previous app may remain visible until DaBroker can draw. No extra delay is added to keep the loading screen visible.

The preview-removal follow-up passed the six startup regressions and an Android debug build. Compiled APK resources were inspected: both default/night launch themes disable the preview, while Android 12+ variants retain the system splash. The Flutter startup sources were verified unchanged in the APK before installing it on the Samsung without clearing account data.

## Reproduce

From `mobile_app/broker_app`, build the normal entry point with opt-in, account-free timing markers:

```powershell
flutter build apk --profile --target-platform android-arm -t lib/main.dart --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dabroker-staging.duckdns.org/api/v1 --dart-define=STARTUP_TRACE=true
adb -s <device-id> install -r -t build/app/outputs/flutter-apk/app-profile.apk
./tool/measure_startup.ps1 -Label sample -Device <device-id> -Runs 3
```

Stop other Flutter runs, unlock the device, and keep DaBroker visible throughout. The helper rejects locked or obscured launches and missing destination markers. It uses the device clock for both endpoints, stores only timing fields in `.dart_tool/startup_sample.json`, and does not save raw logs, tokens or account details. Opt-in markers also emit Dart timeline events for a future deeper native/engine startup trace. Normal builds omit the `STARTUP_TRACE` define and emit no startup metrics.

Restore the normal app after profiling, preserving its data:

```powershell
flutter build apk --debug --target-platform android-arm -t lib/main.dart --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dabroker-staging.duckdns.org/api/v1
adb -s <device-id> install -r -t build/app/outputs/flutter-apk/app-debug.apk
```

## Checks and limits

All 42 authentication/startup tests passed, plus the offline font regression (43 distinct tests). The final callback scheduling change passed the six startup tests and font regression again. These cover signed-in and signed-out routing without a forced wait, waiting for local restoration, optional services starting after navigation, retry, disposal, both themes and 200% text. Both themes' fonts load with runtime fetching disabled. Light and dark startup previews were rendered and visually reviewed. Targeted analysis has no errors or warnings; four informational notices remain for the SDK's existing Material import deprecation. Profile and normal debug APK builds succeeded, and the startup measurement script parsed and ran successfully on all six batches. The normal APK's embedded Dart sources and five bundled font assets were verified before restoration.

Android 12+ resources compile but have not been visually tested on an Android 12+ device. Native iOS launch assets and notification delivery have not been device-tested in this pass. Flutter startup presentation changes apply across platforms. No backend deployment or database migration is needed.

References: [Android splash-screen configuration](https://developer.android.com/develop/ui/views/launch/splash-screen), [Firebase Flutter message handling](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages).
