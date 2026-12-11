# Android built-in Kotlin migration

The app uses AGP 9.3.1 and Gradle 9.5.0. Its separate Kotlin Android plugin has been removed in favor of AGP's built-in Kotlin, following [Flutter's application migration guide](https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-app-developers).

## Configuration

- `android/app/build.gradle.kts`: removes `kotlin-android`. The existing `kotlin.compilerOptions` and matching Java/Kotlin JVM 11 targets remain.
- `android/settings.gradle.kts`: removes the standalone Kotlin Android plugin version declaration.
- `android/gradle.properties`: enables `android.builtInKotlin=true`. The independent `android.newDsl=false` compatibility flag remains for the Flutter/AGP DSL integration; built-in Kotlin does not require suppressing warnings.
- `pubspec.yaml`: declares Flutter 3.47+ and Dart 3.13+. The checked-in dependency graph was resolved and tested with Flutter 3.50.1 / Dart 3.14.0, also used by CI. Use that toolchain to reproduce the lockfile without SDK-driven dependency downgrades.
- `pubspec.lock`: records compatible migrated plugins and their dependency chain. No package-cache patches or dependency overrides are used.

## Migrated plugins

| Plugin | Previous version | Migrated version |
| --- | --- | --- |
| `local_auth_android` | 2.0.8 | 2.3.2 |
| `shared_preferences_android` | 2.4.18 | 2.5.5 |
| `package_info_plus` | 8.3.1 | 10.2.2 |

The upstream changelogs document built-in Kotlin support in [local_auth_android](https://pub.dev/packages/local_auth_android/changelog), [shared_preferences_android](https://pub.dev/packages/shared_preferences_android/changelog), and [package_info_plus](https://pub.dev/packages/package_info_plus/changelog).

`package_info_plus` was constrained by `geolocator_linux`; that implementation moves from 0.2.3 to 0.2.6. The updated package-info dependency requires `win32` 6; updating `flutter_secure_storage_windows` keeps its Windows dependency compatible too. Those transitive dependencies were updated together. The app's secure-storage and location APIs are unchanged.

## Reproduce validation

From `mobile_app/broker_app`:

```powershell
flutter pub get
flutter test
flutter build apk --debug --dart-define=APP_ENV=staging
```

The debug APK uses the staging environment. These commands do not deploy the backend or publish an app release.

Validation with Flutter 3.50.1 / Dart 3.14.0:

- All 155 Flutter tests passed.
- `flutter analyze --no-pub --no-fatal-infos` passed with no errors or warnings; 141 informational deprecation/style notices remain.
- The staging debug APK built successfully, including all three updated plugins. The app/plugin Kotlin Gradle Plugin warnings reported above did not appear in the completed build log.
- `git diff --check` passed.

The first validation attempt reached Kotlin compilation but failed while resolving dependencies from Google Maven and Maven Central because DNS lookup failed. This is separate from the original Kotlin migration warnings. Verify access to `dl.google.com` and `repo.maven.apache.org` before retrying; increasing network timeouts or disabling TLS validation is not part of this migration.

AGP's legacy DSL/Jetifier deprecations and third-party Java deprecation notices are separate from the Kotlin plugin warnings. Future AGP major upgrades still require checking Flutter and plugin compatibility.

## Device smoke checks

Install the newly built debug APK on a test device and confirm that theme/preferences survive reopening the app, secure sign-in still works, biometric authentication works on an enrolled device, and location permission/current-location flows work. Hardware-backed biometric behavior and native Windows/iOS builds are not covered by the Flutter widget suite.
