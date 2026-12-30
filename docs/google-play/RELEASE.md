# Signing and building the release

For whoever builds the app that goes to Google Play.

## The key

A release key already exists. **Use it. Do not create another.** Copies of the app signed with it are already on phones, and Android refuses updates signed with a different key.

| | |
|---|---|
| Where | `DaBroker-signing` in the owner's user folder on the build computer, outside the project |
| Alias | `dabroker` |
| How the build reads it | Four environment variables, in `mobile_app/broker_app/android/app/build.gradle.kts`. Without them the bundle is unsigned and Play refuses it |
| Kept out of Git | `*.p12`, `*.pfx`, `*.jks`, `*.keystore`, `key.properties` |

**Back it up now.** Copy the whole folder to an encrypted USB drive or a password manager that stores files, somewhere other than this computer. Open the copy once to check it. Never send it by email or chat.

When you create the app in Play Console, keep **Play App Signing** on. Google then holds the key that phones check, and this one only proves that uploads come from you. If it is lost, Google can replace an upload key. Phones that installed an APK directly must uninstall it before installing from Play, unless you give Google this same key as the app signing key.

If the key is ever truly gone and nothing was uploaded, make a new one outside the project. The command asks for the password, so it does not stay in the command history:

```bash
keytool -genkeypair -v -storetype PKCS12 -keystore dabroker-release.p12 -alias dabroker -keyalg RSA -keysize 4096 -validity 10000
```

## Build

1. Raise the number after `+` in `version:` in `pubspec.yaml`. Play refuses a number it has seen.
2. In Git Bash, from `mobile_app/broker_app`. `read -s` hides what you type:

   ```bash
   export BROKER_ANDROID_KEYSTORE="C:/path/to/dabroker-release.p12" BROKER_ANDROID_KEY_ALIAS=dabroker
   read -rs BROKER_ANDROID_STORE_PASSWORD && export BROKER_ANDROID_STORE_PASSWORD
   export BROKER_ANDROID_KEY_PASSWORD="$BROKER_ANDROID_STORE_PASSWORD"

   flutter pub get && flutter analyze && flutter test
   flutter build appbundle --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://api.YOUR-DOMAIN/api/v1 --dart-define=WEB_BASE_URL=https://YOUR-DOMAIN
   ```

3. The result is `build/app/outputs/bundle/release/app-release.aab`.

`WEB_BASE_URL` is where the policy and support links open. Without it they open at the API's address, which shows the same pages.

The release holds only the address file of its own `APP_ENV`. The build removes the developers' files and the other server's.

The address can instead go in `assets/config/production.json` as `{"apiBaseUrl": "https://api.YOUR-DOMAIN/api/v1"}`. Then only `APP_ENV` and `WEB_BASE_URL` are needed. That file is inside the app and readable by anyone, so never put a secret in it. It is empty today because the address has not been chosen. Do not pass it to `--dart-define-from-file`: that option needs the name `API_BASE_URL`, and the app would ignore it.

"Release app bundle failed to strip debug symbols" at the end of the build is a false alarm here: the bundle's contents show that they were stripped.

## Check the bundle

| Check | How |
|---|---|
| Signed by the right key | `jarsigner -verify app-release.aab`, and `keytool -printcert -jarfile app-release.aab` shows the same fingerprint as before |
| Version, target, permissions | Play Console shows them after upload. Compare with [PERMISSIONS.md](PERMISSIONS.md) |
| No developer settings | `unzip -l app-release.aab \| grep assets/config` lists one file, `production.json` |
| Address | Install from internal testing and sign in |
| 16 KB pages | Play Console, App bundle explorer, "Memory page size" |

## Last build checked

Built on 30 December 2026 with `APP_ENV=production` and the placeholder address `api.example.com`, to check what a production release contains. **Do not upload or share it:** it cannot reach any server.

| | |
|---|---|
| File | `mobile_app/broker_app/build/app/outputs/bundle/release/app-release.aab`, 67.6 MB. Phones download only their own part |
| App | `com.dabroker.app`, version 1.0.0 (1), Android 7 (24) and later, target 36, not debuggable |
| Signature | Valid. Same certificate as the existing key: SHA-256 `86:E0:27:1C:31:55:B5:9F:61:4A:61:AB:B6:51:DC:53:26:CD:82:8B:A3:5A:10:BE:F0:BC:37:8D:F8:9A:78:66`. This fingerprint is public, not a secret |
| Permissions | As listed in [PERMISSIONS.md](PERMISSIONS.md). No precise or background location |
| Address files | Only `production.json` |
| Searched for and not found | The staging address, demo passwords, Flutterwave keys, test-checkout buttons |
| Found and harmless | `10.0.2.2` and similar: the app replaces such addresses in photo links with its own server's. The words "PRIVATE KEY" in Flutter's own library: a label it can read, not a key |
| Processors | 32-bit ARM, 64-bit ARM, 64-bit Intel |
| 16 KB pages | Checked on the 29 December build: every 64-bit library is aligned to 16 KB or more. No package with native code was added since |
| Before it | `flutter analyze`: no errors or warnings. App tests: [IMPLEMENTATION_REPORT.md](IMPLEMENTATION_REPORT.md) |

Not done: installing this bundle on a phone, or uploading it to Play.
