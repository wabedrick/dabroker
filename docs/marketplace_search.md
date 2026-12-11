# Properties and Lodgings search

Both browse screens use `core/widgets/marketplace_search.dart` for a pinned search summary, integrated filter action, and a search sheet. The search and filter surfaces follow the active light/dark theme. No backend deployment or database migration is needed.

The sheet holds a draft until **Search properties** or **Search stays** is tapped. Closing it discards the draft. Property searches include Buy/Rent; lodging searches include dates and guests. The date calendar returns to the same sheet, retaining the other choices. Confirming a lodging search performs one load and preserves lodging type, currency, and budget. Clearing search removes destination/dates/guests while preserving the separate type and budget filters. The explicit **Reset search and filters** action clears all selections and immediately reloads the feed.

Name/keyword search uses the existing API text query. **Search an area** uses the existing native geocoding package and a 50 km radius. **Use my location** requests the existing location provider. Area lookup has a 10-second timeout and current-location lookup has a 20-second timeout. A failed lookup keeps the sheet open with a message and allows a keyword search instead. Selecting a new keyword clears the old coordinate search. Labels from a previous area search are shown only while their coordinates still match the active search.

The last five confirmed text searches are stored on the device using SharedPreferences, separately for Properties and Lodgings. **Clear history** removes that screen's history. No location coordinates are stored in history.

The original type, price, amenities, sorting, map, and auction controls remain accessible. The integrated filter icon is the sole entry to the advanced filter sheet; duplicate type/budget shortcuts have been removed. Properties retains All/For rent/For sale, and Lodgings retains its lodging categories. Both search bars use tighter padding and a single summary line at normal text size, allowing a second line for larger system text. Bank-owned properties remain sale-only when switching from Buy to Rent.

## Verification

From `mobile_app/broker_app`:

```powershell
flutter test test/core/widgets/marketplace_search_test.dart test/features/browse/premium_browse_test.dart
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
```

Validated with Flutter 3.50.1 / Dart 3.14: all 178 Flutter tests passed, static analysis passed with no errors or warnings (informational deprecation notices remain), and `git diff --check` passed. The search tests cover draft cancellation, a single request on confirmation, retained budgets/types, bank-owned sale restrictions, reset, local history, location failure, date/guest drafts, both themes, and narrow screens with larger text.

The compact search-bar follow-up passed all 33 targeted search/browse tests, including filter-sheet access and large-text layouts in both themes.

On a device, check native location permission denial/retry and an area lookup such as Kampala. Open each search sheet, edit and close it, then confirm that only tapping Search changes the feed. For stays, choose dates, return to the sheet, change guests, and submit. Check that type/budget choices survive and that Clear search and Clear history work independently. Check both themes, keyboard visibility, and larger system text. Native GPS/geocoding availability still depends on the device and its connectivity.

## Header location consistency

Both headers use `core/widgets/browse_location_button.dart` and the same location provider:

- **Near me** acquires a valid location, clears a previous text destination, searches within 50 km, and selects nearest-first sorting. Other filters remain, including lodging dates/guests and budget changes made while GPS is pending.
- While acquiring location, both show the same labelled spinner and disable the button. Concurrent calls share a lookup. Acquisition times out after 20 seconds and permits retry; a late result cannot overwrite a newer request or a cleared location state.
- **Clear location** removes that feed's coordinates/radius (and lodging map bounds) and nearest sorting. It preserves other filters and does not clear the other screen's search or request GPS again.
- Disabled services and permanently blocked permission show the same **Settings** action, opening location settings or app settings respectively. Ordinary denial can be retried. A failed Settings launch produces a message; after changing permission, tap Near me again.
- Cached coordinates are accepted only when valid, no more than five minutes old, and not dated in the future. Missing cache support falls back to live location. Failed requests clear old position/error flags before retrying.

Android declares coarse/fine location permissions. iOS now declares `NSLocationWhenInUseUsageDescription` for nearby listings; it does not request background location.

Location verification includes 35 targeted provider/browse tests and the full 178-test Flutter suite, plus all six `PremiumBrowseTest` cases (56 assertions) against an isolated in-memory database. The API test checks actual radius exclusion, nearest-first ordering, and omission of listings without coordinates for both endpoints. No backend runtime code or schema changed.

Device check: repeat Near me → Clear location on both screens with a budget/type selected; confirm the same loading/active icons and preserved filters. Disable location services, deny permission, block permission permanently, open Settings, then enable access and retry. Check iOS's permission prompt on a Mac/iPhone build and Android GPS on a phone. Native device behavior was not exercised by the automated tests.
