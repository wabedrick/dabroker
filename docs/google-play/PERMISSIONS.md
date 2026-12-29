# Android permissions

For whoever fills in Play Console and reviews releases. Read from the merged manifest of the release bundle built on 29 December 2026, so it includes what packages add. Check again when a package is added.

| Permission | Added by | Why it is needed | Asked when | If refused | Play declaration |
|---|---|---|---|---|---|
| `INTERNET`, `ACCESS_NETWORK_STATE` | App, Firebase | Everything comes from the server | Never asked | – | No |
| `ACCESS_COARSE_LOCATION` | App | Show places nearby | On tapping "use my location" | Search by area | No |
| `ACCESS_FINE_LOCATION` | App | Put a listing at its exact place on the map | Same prompt; people can choose approximate | Move the map pin by hand | **Yes**, see section 13 of [the audit](AUDIT.md) |
| `POST_NOTIFICATIONS` | App, Firebase | Messages, bookings and viewings | After signing in | The in-app list still works | No |
| `USE_BIOMETRIC`, `USE_FINGERPRINT` | App, `local_auth` | Unlock bookings saved on the phone. The second is the old name, for Android 9 and earlier | Opening them offline | Go online instead | No |
| `WAKE_LOCK` | Firebase | Finish receiving a notification | Never asked | – | No |
| `com.google.android.c2dm.permission.RECEIVE` | Firebase | Receive notifications | Never asked | – | No |
| `com.dabroker.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | AndroidX | Private to the app; stops other apps sending it events | Never asked | – | No |

## Not requested

Background location, camera, microphone, contacts, phone, SMS, calendar, storage, photos and videos, and the advertising identifier. None is in the merged manifest.

- **Photos** are chosen with `image_picker`, which opens Android's own picker and needs no permission.
- **Other apps:** the only package visibility entry is Flutter's text-selection menu. WhatsApp and maps are opened as ordinary web links.

## Open decision

The app could drop precise location. People listing a property would then start from an approximate place and move the pin by hand, and Google would not need a declaration.
