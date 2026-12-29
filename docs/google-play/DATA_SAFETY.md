# Proposed Data safety answers

For the person filling in Play Console. Based on the code on 29 December 2026; check again before every release that adds a package or a provider. The definitions are [Google's](https://support.google.com/googleplay/android-developer/answer/10787469).

- **Does the app collect or share data?** Yes.
- **Is it encrypted in transit?** Yes.
- **Can people ask for deletion?** Yes: `https://<production address>/delete-account`.
- **Used for adverts or tracking, or sold?** No.

| Data type | Collected | Required | Purpose |
|---|---|---|---|
| Name, email address, user ID | Yes | Yes | App functionality, account management, fraud prevention |
| Phone number | Yes | Optional | App functionality, account management |
| Address (of listings) | Yes | Optional | App functionality |
| Other personal info (identity and ownership documents) | Yes | Optional | Fraud prevention |
| User payment info (hosts' payout account) | Yes | Optional | App functionality |
| Purchase history (bookings, payments) | Yes | Optional | App functionality, account management |
| Precise and approximate location | Yes | Optional | App functionality |
| Messages in the app | Yes | Optional | App functionality |
| Photos | Yes | Optional | App functionality |
| Other user content (listings, reviews, reports) | Yes | Optional | App functionality, fraud prevention |
| Search words sent to smart search | Yes | Optional | App functionality |
| Device or other IDs (notification token) | Yes | Optional | App functionality |

Not collected: contacts, calendar, SMS, health, web browsing, installed apps, card numbers (typed on Flutterwave's page), fingerprints (checked by the phone).

## Sharing

Google does not count companies that process data only for you, or data people choose to send to someone else. On that reading the answer is **no sharing**, provided each company below works for you under its terms. The owner must confirm that.

| Company | Receives |
|---|---|
| Flutterwave | Name, email address, amount |
| Google Firebase | Notification token and text |
| OpenStreetMap | Network address and map area viewed |
| OpenAI | Words typed into smart search |
| Hosting, storage and email providers | What they store or send for us |

The app has no crash-reporting or analytics package. Google may still collect technical data for Firebase; compare with [Firebase's own list](https://firebase.google.com/docs/android/play-data-disclosure).
