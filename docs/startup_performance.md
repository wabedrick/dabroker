# Startup performance and presentation

## Changes

- Removed the fixed 2.5-second splash delay. Session restoration starts immediately, and the destination opens as soon as it finishes, without an extra route transition.
- Load local configuration, preferences and the application directory concurrently. Firebase initialization and notification permission/token setup begin after the destination's first frame. Notification setup failures do not interrupt navigation.
- Replaced the bouncing logo and staggered promotional text with a compact mark, DaBroker wordmark, quiet progress indicator and theme-aware background. The waiting/error content scrolls for larger text and small screens. Unexpected session restoration errors offer a retry without clearing account data.
- Android 11 and earlier show the DaBroker logo, wordmark and “Find your next place.” message in the native launch window while Flutter starts. This covers the otherwise blank interval before the loading screen can render. Android 12+ keeps its system splash and displays the same wording in its branding area. Native launch, Flutter loading and system bars share DaBroker's primary brand green (`#0B8A6E`) in both themes. White branding, dark caption text and a white retry button keep the startup content legible. The destination then follows the user's saved theme.
- Bundle the existing DM Sans and DM Serif Display fonts and disable runtime font fetching in the normal app entry point. Five font files add 245,620 bytes, plus about 9 KB of license text. The font SHA-256 hashes were checked against the installed `google_fonts` descriptors. Their SIL Open Font License notices are in `assets/fonts/`.

## Debug builds versus release builds (December 2026)

Opening the app took over 15 seconds on the test Samsung (Galaxy A10s, SM-A107F, Android 10). The phone was running a **debug** build. Debug builds run unoptimised Dart through the JIT, ship a 172 MB APK, and keep the Java/Kotlin code unshrunk. On this phone, Android alone took 8–9 s to show the first native frame. Launch to the welcome screen took about 13–13.7 s, about 15 s counting the tap and the launcher animation. The Dart startup path is unchanged and only restores the session from local storage; no app-code change was needed.

The same source built in release mode (AOT-compiled Dart, R8-shrunk code, 24.7 MB) was measured with `tool/measure_startup.ps1` (five forced cold launches):

| Build | Launch 1 | Launch 2 | Launch 3 | Launch 4 | Launch 5 |
|---|---:|---:|---:|---:|---:|
| Debug (installed app, screen polling) | ~13,055 | ~13,705 | | | |
| Profile (AOT) | 8,602.7* | 4,243.3 | 4,931.3 | 4,862.6 | |
| Release | 2,272.2* | 1,166.8 | 1,093.9 | 1,106.8 | 1,050.6 |

\* First launch after installing, while Android optimises the new APK.

The debug figures come from polling the screen until the welcome text appeared, so they are approximate (±1 s). Profile and release figures use the device-clock markers described below. In release, Dart takes about 0.43–0.59 s from `main()` to the welcome frame, most of it session restoration from encrypted storage.

**Use a release build for everyday use on a phone and when judging speed.** Debug builds are for hot reload and debugging only. To install one without clearing account data:

```powershell
./tool/install_device_release.ps1 -Device <device-id>
```

Without the `BROKER_ANDROID_*` release keystore variables, the script signs the APK with this computer's Android debug key, the same key as locally installed debug builds. `adb install -r` can then replace the app in place. The script never uninstalls; if the keys differ, Android refuses the update and leaves the app untouched. A debug-key-signed release APK is for local testing only and must not be distributed.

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

These measurements predate the launch-presentation follow-ups. Initially disabling the icon-only preview exposed a blank interval before Flutter's first frame, so the native preview is now enabled with the full branding and tagline instead. This is a presentation fix, not a claim of another startup speed improvement. No extra delay is added to keep either loading view visible.

The blank-screen correction passed the six startup regressions and an Android debug build. Native text uses vector paths generated from the bundled DM Sans fonts by `tool/generate_android_startup_wordmark.py` (Python with `fontTools` is only needed to regenerate those committed XML files, not to build or run the app). Native logo/text layouts use layer sizing supported by this app's minimum Android API 24. Both generated vectors total about 26 KB of source XML. The Flutter startup sources were verified unchanged in the APK before installation without clearing account data.

On the unlocked Samsung, a cold-launch capture requested shortly after launching showed the native logo, DaBroker wordmark and “Find your next place.” message before the Flutter app window gained focus. The final capture also confirmed matching dark status/navigation bars. The app subsequently reached the foreground. This checks the formerly blank native interval; it is not a fresh startup timing benchmark. Android 12+ branding resources compile, but still require a device visual check.

The subsequent brand-green background update passed all six startup regressions, Android debug compilation and targeted analysis (one existing Material import deprecation notice). Both Flutter startup themes were rendered and visually reviewed. The caption contrast against the green background is 4.52:1; the large bold white wordmark and progress indicator are 4.31:1. The new build was installed without clearing app data.

## Reproduce

From `mobile_app/broker_app`, build the normal entry point with opt-in, account-free timing markers:

```powershell
flutter build apk --profile --target-platform android-arm -t lib/main.dart --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dabroker-staging.duckdns.org/api/v1 --dart-define=STARTUP_TRACE=true
adb -s <device-id> install -r -t build/app/outputs/flutter-apk/app-profile.apk
./tool/measure_startup.ps1 -Label sample -Device <device-id> -Runs 3
```

Stop other Flutter runs, unlock the device, and keep DaBroker visible throughout. The helper rejects locked or obscured launches and missing destination markers. It uses the device clock for both endpoints, stores only timing fields in `.dart_tool/startup_sample.json`, and does not save raw logs, tokens or account details. Opt-in markers also emit Dart timeline events for a future deeper native/engine startup trace. Normal builds omit the `STARTUP_TRACE` define and emit no startup metrics.

Restore the normal (release) app after profiling, preserving its data:

```powershell
./tool/install_device_release.ps1 -Device <device-id>
```

## Checks and limits

All 42 authentication/startup tests passed, plus the offline font regression (43 distinct tests). The final callback scheduling change passed the six startup tests and font regression again. These cover signed-in and signed-out routing without a forced wait, waiting for local restoration, optional services starting after navigation, retry, disposal, both themes and 200% text. Both themes' fonts load with runtime fetching disabled. Light and dark startup previews were rendered and visually reviewed. Targeted analysis has no errors or warnings; four informational notices remain for the SDK's existing Material import deprecation. Profile and normal debug APK builds succeeded, and the startup measurement script parsed and ran successfully on all six batches. The normal APK's embedded Dart sources and five bundled font assets were verified before restoration.

Android 12+ resources compile but have not been visually tested on an Android 12+ device. Native iOS launch assets and notification delivery have not been device-tested in this pass. Flutter startup presentation changes apply across platforms. No backend deployment or database migration is needed.

References: [Android splash-screen configuration](https://developer.android.com/develop/ui/views/launch/splash-screen), [Firebase Flutter message handling](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages).
