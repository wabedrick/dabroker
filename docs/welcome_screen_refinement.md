# Welcome screen refinement

The Flutter welcome screen uses a bundled property photograph, a compact DaBroker identity, and the headline “Find your next place.” Create Account is the primary action, followed by Sign In and Browse as Guest. Existing registration, login and guest routes are preserved; repeated navigation callbacks cannot open duplicate forms.

The screen supports light and dark themes, narrow phones, landscape and wide windows, and enlarged text. Content scrolls when needed. The action panel has a short entrance transition that is disabled when the device requests reduced motion. The decorative photograph has no accessibility announcement and requires no network request. Image decoding is constrained to the displayed width, capped at 1440 physical pixels. The asset is 1200 × 800 pixels and 420,352 bytes.

Registration's role dropdown now expands within its available width, fixing a horizontal overflow exposed by navigating from the welcome screen on a phone.

## Photograph credit

- Photographer: You Le (@le_y0u).
- Source: https://unsplash.com/photos/modern-house-nestled-among-lush-green-tropical-trees-I7fSJgJh3w8
- Download: https://images.unsplash.com/photo-1768721301742-80de5237d91c?auto=format&fit=max&fm=webp&q=78&w=1200
- License: https://unsplash.com/license (reviewed 14 December 2026).
- Location on source: Kota Kinabalu, Malaysia. This is an illustrative photograph, not a DaBroker listing or a claim about inventory in Uganda.

## Local checks

Run from `mobile_app/broker_app`:

```powershell
flutter test test/features/auth
dart analyze lib/features/auth/screens/welcome_screen.dart lib/features/auth/screens/register_screen.dart test/features/auth/welcome_screen_test.dart
flutter build apk --debug --target-platform android-arm --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dabroker-staging.duckdns.org/api/v1
```

Welcome tests cover both themes at 320 × 568, 390 × 844, 900 × 400 and 1280 × 800, with normal and 200% text, action reachability, primary-button contrast, registration/login/guest navigation, duplicate navigation prevention and reduced motion.

Validation on 14 December 2026: all 36 authentication tests passed; the 19 welcome tests passed again after strengthening navigation and reduced-motion assertions. Light, dark and wide previews were rendered and visually reviewed. The Android debug build passed. Targeted analysis reported no errors or warnings and three informational notices about the SDK's existing Material import deprecation.

Manual review: open the signed-out welcome screen, switch device themes, open each destination and return, and check landscape and enlarged text. An existing authenticated session bypasses the welcome screen. No backend deployment or database migration is required for this screen change.
