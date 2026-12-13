# Inquiries and messaging

The Flutter inbox now loads every API page through **Load more conversations**, supports pull-to-refresh and keeps cached rows visible when a refresh fails. It resets with the signed-in account. Conversation cards show the other participant where supplied by the API, property context, conversation status and explicit unread metadata. When the list API supplies only the original inquiry, its preview is labeled **Initial inquiry**; it is not presented as the latest reply. Missing counterpart names use a neutral fallback.

Chat uses immutable message histories and appends server receipts without modifying Freezed collections. Reads are single flight; reads started before a send cannot replace the acknowledged reply. Existing acknowledged history is retained if a subsequent snapshot is stale. Unchanged message snapshots do not recreate the message presentation list. Formatting and site-visit parsing occur outside widget build methods.

Sending requires nonempty text within the backend's 1,000 Unicode-code-point limit. The composer disables repeat sends during a request. A confirmed response clears the matching draft; an unconfirmed response keeps it and asks the user to refresh before trying again. There is **no automatic POST retry**. The current server has no message idempotency key, so a response lost after a committed send can still cause duplication if the user manually sends again without checking. Drafts are held in memory, not persisted after closing the screen or restarting the app.

Polling pauses while the app is inactive or the chat is covered by another route. It resumes on foregrounding or the next visible-route tick. New replies keep readers at their current scroll position; **New messages** returns them to the latest reply. Account changes clear the draft and replace the conversation provider, and disposed requests cannot publish into a replacement account. Sign-out disables conversation fetching and sending.

Booking chats keep the existing booking-to-inquiry lookup and message endpoint. Site-visit cards keep their copy and WhatsApp actions; their header now wraps within narrow chat bubbles with enlarged text. Sender-provided site-visit status remains a message display, not a new approval or scheduling workflow.

This stage changes Flutter only. No database migration or backend deployment is needed. Existing backend participant and listing-manager authorization remains authoritative. It does not change inquiry creation, backend thread ordering, realtime broadcasts, push notifications, or history pagination inside an individual chat. No physical-device frame-rate improvement is claimed.

## Validation

- The full Flutter suite passed all 345 tests. After the final same-second ordering correction, all 33 affected messaging, contact and marketplace UI checks passed, including the new ordering regression test.
- Static analysis reported no errors or warnings. Four informational Material import deprecation notices remain; the final conversation notifier and its state tests have no analysis issues.
- The final Android ARM debug APK built successfully using the hosted staging API configuration. No Android device was connected for installation or a physical-device smoke test.

## Local verification

From `mobile_app/broker_app`:

```powershell
flutter test test/features/inquiries test/features/marketplace/property_contact_test.dart test/features/marketplace_ui/marketplace_ui_test.dart
```

- Sign in with two disposable test accounts on separate devices. Open a property inquiry and exchange messages; confirm each reply appears once and a successful send clears the draft.
- Exchange rapid replies within the same second and confirm their order follows the conversation rather than the alphabetical order of their IDs.
- Open a booking's chat. Confirm it loads the booking inquiry and replies go to the same conversation.
- Disable networking during a send. Confirm the draft remains; reconnect and refresh the chat before retrying to check whether the previous send was stored.
- Open enough inquiries to reach multiple pages. Load another page, refresh and retry a failed request without losing the visible cached rows.
- Open a conversation and return to the inbox to refresh its read state. Check that previews labeled Initial inquiry are understood as original messages.
- Scroll up through a long conversation. Receive another reply and confirm the screen stays in place until New messages is tapped.
- Background the app or navigate to another route, then return. Check that polling resumes and the draft remains available within the same account.
- Switch accounts or sign out. The previous conversation and draft must not remain visible.
- Repeat with large system text, an open keyboard, both themes and a site-visit message. Check copy and WhatsApp actions on a device with those services available.
