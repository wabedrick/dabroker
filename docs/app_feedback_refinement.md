# App feedback refinement

The Flutter app uses shared feedback presentation for success, error, warning and informational messages. This covers authentication, listings and rooms, saved listings, maps, bookings, inquiries, auctions, subscriptions, promotions, profile and administration.

## Presentation

- Transient messages use a floating neutral surface, rounded corners, a tonal status icon, readable text, a close button and any existing contextual action.
- Persistent errors and warnings use `AppNotice`, with an explicit retry or review action where applicable. Field validation remains next to the affected input.
- Success uses green, errors muted red, warnings amber and information blue. Every tone has separate light/dark background and foreground values, with tested text contrast of at least 4.5:1. Colour is accompanied by an icon and semantic label.
- Long transient messages scroll within a height constraint. Tests cover a short 320 × 420 screen, 200% text and an open keyboard, including an action button.
- New messages replace obsolete queued notices. Errors remain visible longer than routine confirmations; users can dismiss them. Framework accessibility timeout behaviour remains available.
- Dialog surfaces and form error colours adapt to the current theme.

## Wording and behaviour

108 existing transient message call sites now explicitly select a tone. Confirmations describe the actual result: a submitted booking remains a request, a deletion request remains pending approval, and an uncertain payment, bid or message delivery never claims success.

`ApiErrorHandler` preserves actionable validation messages and maps common sign-in errors to plain language. It suppresses server diagnostics, stack traces, filesystem paths and recognised credential-bearing errors. HTTP 5xx responses show a safe temporary-unavailability message. Authentication control codes retain their existing routing behaviour.

No API routes, permissions, transaction handling or automatic retry behaviour were changed. The work is in Flutter and requires an updated app build; it does not require a backend migration or PHP-FPM reload.

## Local review checklist

1. Switch between light and dark themes. Save and unsave a listing, then confirm the message and close button remain readable.
2. Try an existing registration email and an incorrect sign-in. Confirm plain-language guidance without technical exception text.
3. Disconnect the network and open a listing feed. Confirm the persistent error and working retry after reconnecting.
4. Trigger a missing required field. Confirm field-level validation remains visible and readable.
5. Check verification resend and contextual sign-in/review actions. Confirm each retains its original destination.
6. Use large system text and open the keyboard. Confirm long notices can be read and dismissed without overflow.
7. Review booking, payment and auction uncertainty notices using local test fixtures. Avoid retrying a real transaction merely to inspect its styling.

Automated coverage includes palette contrast, neutral message text/action contrast, constrained layouts, persistent retry, semantic announcements, safe error messages and the existing feature regression suite. Generated logs and visual previews are kept under the ignored `.dart_tool` directory.

Validation on 14 December 2026: all 426 Flutter tests passed. A subsequent focused run passed 21 feedback/error tests and a separate visual preview test after modernising the semantics assertion. Both theme previews were inspected with text and icon fonts loaded. Static analysis reported no errors or warnings; informational notices remain, mainly existing Flutter Material deprecations. This is functional and layout validation, not a new device frame-time benchmark.
