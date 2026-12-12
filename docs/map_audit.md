# Map audit and refinement

## Surfaces checked

| Surface | Changes |
| --- | --- |
| Properties browse map | Price pins, full-price detail previews, fit/zoom controls, explicit pagination, loading/error/empty states, camera refresh when filters change, removal of stale selections. The List button and attribution have separate space. |
| Lodgings browse map | Same shared map presentation, Kampala fallback, explicit pagination, access even from an empty result set, nearby toggle, and retained Search this area functionality. Viewport search preserves the camera and stay/budget/type filters while removing coordinate-only nearest sorting. |
| Coincident pins | A chooser makes each listing accessible when multiple listings share the same coordinates. No listing counts were added. |
| Listing details | Both properties and lodgings have a location preview, fullscreen map, and directions. Invalid/missing positions are excluded. Failed external-map launches give feedback. |
| Owner location picker | Starts at Kampala without treating that fallback as a selected pin. Confirmation requires an initial valid pin, GPS result, searched place, or manual map movement. Async GPS/search results cannot overwrite a newer manual selection. Controllers are disposed. |
| Property/lodging forms | Shared GPS handling with timeout, retry and Settings feedback; requests cannot update a disposed form or overwrite edited coordinates. Optional coordinates must be supplied as a valid pair; signed input is supported. |
| Web detail maps | Valid zero coordinates and Laravel decimal-string coordinates are normalized correctly. Maps recenter when a listing changes. Pins render locally without an icon CDN, failed tiles can be retried, and failed map imports leave directions accessible. |

## Shared implementation

Mobile map support lives in `mobile_app/broker_app/lib/core/maps/`. Both browse maps use `ListingMap`; both detail screens use `ListingLocationMap`. Native tiles have consistent app identification, visible attribution, loading state, timeout/retry feedback and dark-theme rendering. Tests inject local in-memory tiles and fake GPS/geocoding; automated runs do not download public tiles.

OpenStreetMap remains the default basemap. Flutter Map's built-in caching honours response cache headers. Tiles are requested on demand; no bulk downloading or offline-map feature was added. The service is external and availability is not guaranteed. See the [OSM tile usage policy](https://operations.osmfoundation.org/policies/tiles/). Native builds can change the tile URL with `--dart-define=MAP_TILE_URL=...`; an alternate provider may also require changing its attribution.

Coordinates are validated before constructing map points, including finite-value and geographic-range checks. Explicit `(0,0)` coordinates are valid; missing data is never silently saved as `(0,0)`. Existing invalid database rows are not changed or deleted. Map pagination is explicit: users can load further results rather than assuming the first API page represents every listing. Coincident pins are grouped to five decimal places; nearby but distinct pins can still be explored by zooming in.

No database migration or backend runtime change is required. Mobile changes require rebuilding the app. Web changes require the usual web build/deployment; this task does not deploy either application.

## Checks and remaining verification

Validation completed: 188 Flutter tests passed, all nine focused map tests passed after the final viewport correction, all 34 web tests passed, the production web build succeeded, and Flutter analysis passed without errors or warnings (informational deprecations remain). `git diff --check` passed. No Android/iOS release build or deployment was performed.

Run from `mobile_app/broker_app`:

```powershell
flutter test --no-pub
flutter analyze --no-pub --no-fatal-infos
```

Run `npm test` and `npm run build` from `web_app`.

The mobile map tests cover pin selection, updated result sets, pagination callbacks, zoom/fit controls, coincident-pin selection, viewport preservation, tile retry/stale callbacks, failed GPS, zero coordinates, picker search/confirmation, late GPS responses, detail fullscreen navigation and failed directions launches. Browse-provider tests cover the viewport query retaining dates/guests/budget and clearing stale nearest sorting. Web tests cover API decimal strings, zero/invalid coordinates and the directions URL contract.

The in-app browser connection failed during this audit (`sandboxPolicy` missing in its tool bridge), so a live browser visual inspection could not be completed. Native GPS, native geocoding, real tile connectivity, and external directions-app opening still need a device check. iOS requires a Mac/iPhone build for that check.

Manual checklist:

1. Open each browse map in light/dark mode; pan, zoom, fit all pins, select a preview, open details, and return to the list.
2. Load another page, change filters, and confirm that old selections disappear and new locations fit correctly. Check coincident pins using two listings at the same location.
3. On Lodgings, pan and choose Search this area. Confirm the viewport stays put and dates, guests and budget remain selected. Repeat from an empty list.
4. Disable connectivity to check tile feedback and retry; confirm attribution stays visible above other controls.
5. Create/edit a listing with location permission denied. The picker must not confirm the default centre. Search for a place, move the pin, confirm, save, and reopen to verify persistence.
6. Test zero and negative coordinates, blocked permission → Settings → retry, larger text, fullscreen detail maps and directions.

## Flutter refinement, stage 5 (12 December 2026)

The owner picker now keeps its FlutterMap widget stable during manual panning and updates the confirmation area independently. Manual placement immediately abandons the local busy state of an older GPS/geocoding request. Late results cannot move the pin or clear the busy state of a newer place search. Native work may still finish; no OS cancellation is claimed. The picker footer scrolls within a bounded height on short screens or with large text.

Browse-map zoom buttons now expose the existing explicit Search this area action where supported. External destination/filter changes refit matching pins even if the returned listing coordinates are unchanged. Viewport searches still preserve their camera and filters. Coincident-location choosers build their row widgets on demand and guard against duplicate sheets. Preview thumbnails decode to their 64-logical-pixel display slot, capped at 512 physical pixels. The Lodgings map header now observes destination changes through the same location-button contract as its browse header, so late GPS cannot replace a newer destination.

No property viewport-search API was added: Properties retains its existing filter/nearby map behavior, and Lodgings retains bounds search. Existing listing selection, explicit pagination, tile failure/retry, attribution, directions, GPS permission/settings handling, and zero-coordinate validation remain covered. Native GPS, real geocoding, public tile connectivity and external directions launches still require manual device checks; the performance fixture uses local tiles and an initial pin.

All 78 affected map/GPS/browse tests passed, including short-screen/large-text layout, stale/replacement lookups, unchanged-pin refitting, zoom-triggered area search, large choosers and physical thumbnail sizing. Device measurements and build results are recorded in [the Flutter performance guide](flutter_properties_performance.md). These changes require an updated Flutter app and no backend deployment or migration.
