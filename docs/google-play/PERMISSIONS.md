# Android permissions

For whoever fills in Play Console and reviews releases. Read from the merged manifest of the release bundle built on 30 December 2026, so it includes what packages add. Check again when a package is added.

| Permission | Added by | Why it is needed | Asked when | If refused | Play declaration |
|---|---|---|---|---|---|
| `INTERNET`, `ACCESS_NETWORK_STATE` | App, Firebase | Everything comes from the server | Never asked | – | No |
| `ACCESS_COARSE_LOCATION` | App | Show places nearby | On tapping "use my location", or "Show my area" on the map | Search by area, or move the map | No |
| `POST_NOTIFICATIONS` | App, Firebase | Messages, bookings and viewings | After signing in | The in-app list still works | No |
| `USE_BIOMETRIC`, `USE_FINGERPRINT` | App, `local_auth` | Unlock bookings saved on the phone. The second is the old name, for Android 9 and earlier | Opening them offline | Go online instead | No |
| `WAKE_LOCK` | Firebase | Finish receiving a notification | Never asked | – | No |
| `com.google.android.c2dm.permission.RECEIVE` | Firebase | Receive notifications | Never asked | – | No |
| `com.dabroker.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | AndroidX | Private to the app; stops other apps sending it events | Never asked | – | No |

## Not requested

Precise location, background location, camera, microphone, contacts, phone, SMS, calendar, storage, photos and videos, and the advertising identifier. None is in the merged manifest.

- **Photos** are chosen with `image_picker`, which opens Android's own picker and needs no permission.
- **Other apps:** the only package visibility entry is Flutter's text-selection menu. WhatsApp and maps are opened as ordinary web links.

## Location

The owner chose approximate location on 30 December 2026. The phone gives only a general area, so Google's precise-location declaration is not needed. The manifest also removes precise and background location if a package ever adds them, and `test/release/android_release_test.dart` checks that.

A listing still has an exact position. The person places the pin on the map, or types the numbers, and confirms. The phone's own position only moves the map to the right area and can never be saved as the pin.
