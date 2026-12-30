# Proposed Data safety answers

For the person filling in Play Console. Based on the code of the Android app and its server on 30 December 2026. Check again before every release that adds a package or a provider. The definitions are [Google's](https://support.google.com/googleplay/android-developer/answer/10787469): data is **collected** when it leaves the phone, and **shared** when it is passed to a third party that is not working for you.

## The main questions

| Question | Answer |
|---|---|
| Does the app collect or share any of the required data types? | Yes |
| Is all of it encrypted in transit? | Yes. Release builds refuse addresses without HTTPS ([app_config.dart](../../mobile_app/broker_app/lib/core/config/app_config.dart)) |
| Can people ask for their data to be deleted? | Yes: `https://<production address>/delete-account`, or Profile, Delete account |
| Used for advertising, analytics or marketing, or sold? | No |

## Answers for each data type

"Required" means that people cannot use an account without it. Browsing needs no account.

| Data type | Collected | Shared | Required or optional | Processed ephemerally | Purposes |
|---|---|---|---|---|---|
| Name | Yes | No | Required | No | App functionality, Account management, Fraud prevention |
| Email address | Yes | No | Required | No | App functionality, Account management, Fraud prevention |
| User IDs | Yes | No | Required | No | App functionality, Account management |
| Address, including the map position of a listing | Yes | No | Optional | No | App functionality |
| Phone number | Yes | No | Optional | No | App functionality, Account management |
| User payment info | Yes | No | Optional | No | App functionality |
| Purchase history | Yes | No | Optional | No | App functionality, Account management, Fraud prevention |
| Approximate location | Yes | No | Optional | No | App functionality |
| Other in-app messages | Yes | No | Optional | No | App functionality, Fraud prevention |
| Photos | Yes | No | Optional | No | App functionality, Fraud prevention |
| Files and docs | Yes | No | Optional | No | Fraud prevention |
| In-app search history | Yes | No | Optional | No | App functionality |
| Other user-generated content | Yes | No | Optional | No | App functionality, Fraud prevention |
| Other actions | Yes | No | Optional | No | App functionality |
| Device or other IDs | Yes | No | Optional | No | App functionality |

All of it can be deleted, with one exception: records of bookings, payments and bids are kept for 5 years without the person's name. [RETENTION.md](RETENTION.md) has the details.

"Fraud prevention" is Google's "Fraud prevention, security, and compliance".

## Where each comes from, who handles it, and the code

| Data type | Origin | Handled by | Main source files |
|---|---|---|---|
| Name | Typed at sign-up | Hosting; Flutterwave when paying | [RegisterRequest.php](../../backend/api/app/Http/Requests/Auth/RegisterRequest.php), [BookingPaymentService.php](../../backend/api/app/Services/BookingPaymentService.php) |
| Email address | Typed at sign-up | Hosting, email service; Flutterwave when paying | [RegisterRequest.php](../../backend/api/app/Http/Requests/Auth/RegisterRequest.php), [BookingPaymentService.php](../../backend/api/app/Services/BookingPaymentService.php) |
| User IDs | Created by our server | Hosting | [User.php](../../backend/api/app/Models/User.php) |
| Address | Typed for a listing, with the map pin that its owner places by hand and confirms | Hosting; the phone's address service, when they search for a place | [StorePropertyRequest.php](../../backend/api/app/Http/Requests/Property/StorePropertyRequest.php), [StoreLodgingRequest.php](../../backend/api/app/Http/Requests/Lodging/StoreLodgingRequest.php) |
| Phone number | Typed at sign-up, in the profile, a listing or an enquiry | Hosting | [RegisterRequest.php](../../backend/api/app/Http/Requests/Auth/RegisterRequest.php), [ContactOwnerRequest.php](../../backend/api/app/Http/Requests/Property/ContactOwnerRequest.php) |
| User payment info | Typed by hosts: mobile money or bank account for payouts | Hosting. Stored encrypted | [SavePayoutAccountRequest.php](../../backend/api/app/Http/Requests/Payment/SavePayoutAccountRequest.php), [HostPayoutAccount.php](../../backend/api/app/Models/HostPayoutAccount.php) |
| Purchase history | Bookings, amounts, payment status, bids | Hosting; Flutterwave holds its own record | [Booking.php](../../backend/api/app/Models/Booking.php), [FlutterwaveCheckout.php](../../backend/api/app/Models/FlutterwaveCheckout.php), [Bid.php](../../backend/api/app/Models/Bid.php) |
| Approximate location | Phone, after tapping "use my location"; area searched. The phone itself blurs it, because the app has no permission for more | Hosting; map images from OpenStreetMap | [location_provider.dart](../../mobile_app/broker_app/lib/core/providers/location_provider.dart), [map_support.dart](../../mobile_app/broker_app/lib/core/maps/map_support.dart) |
| Other in-app messages | Typed in enquiries and chats | Hosting; notification text passes through Firebase | [PropertyInquiryMessage.php](../../backend/api/app/Models/PropertyInquiryMessage.php), [PropertyInquiryReplyNotification.php](../../backend/api/app/Notifications/PropertyInquiryReplyNotification.php) |
| Photos | Chosen by the person: listings, profile, proof of identity or ownership | Hosting, file storage | [ListingPhotoStorage.php](../../backend/api/app/Services/ListingPhotoStorage.php), [UploadProfilePhotoRequest.php](../../backend/api/app/Http/Requests/Auth/UploadProfilePhotoRequest.php) |
| Files and docs | Chosen by the person: identity and ownership documents | Private file storage | [SubmitVerificationRequest.php](../../backend/api/app/Http/Requests/Verification/SubmitVerificationRequest.php), [MarketplaceEvidence.php](../../backend/api/app/Models/MarketplaceEvidence.php) |
| In-app search history | Typed in search. Sent to our server with the search; we save no history, but server logs may keep the address of the request | Hosting | [property_repository.dart](../../mobile_app/broker_app/lib/features/properties/repositories/property_repository.dart) |
| Other user-generated content | Typed: listings, reviews, reports, profile text, notes to hosts | Hosting | [StoreRatingRequest.php](../../backend/api/app/Http/Requests/Rating/StoreRatingRequest.php), [ContentReport.php](../../backend/api/app/Models/ContentReport.php), [StoreBookingRequest.php](../../backend/api/app/Http/Requests/Booking/StoreBookingRequest.php) |
| Other actions | Saved listings and blocked people | Hosting | [PropertyFavorite.php](../../backend/api/app/Models/PropertyFavorite.php), [UserBlock.php](../../backend/api/app/Models/UserBlock.php) |
| Device or other IDs | Notification token and Firebase installation ID | Google Firebase; hosting keeps the token | [firebase_push_messaging.dart](../../mobile_app/broker_app/lib/core/notifications/firebase_push_messaging.dart), [UpdateDeviceTokenRequest.php](../../backend/api/app/Http/Requests/Notification/UpdateDeviceTokenRequest.php) |

## Not collected

| Data type | Why the answer is no |
|---|---|
| Precise location of the person | The app cannot read it. A listing's exact map position describes a building and is entered by hand, so it is declared under Address, not as the person's location. It is public when the listing is |
| Card numbers, mobile money PINs | Typed on Flutterwave's page, in the phone's browser. We receive only the result |
| Crash logs, diagnostics, other performance data | The app has no crash-reporting or analytics package. Its startup timer works only in test builds and sends nothing |
| App interactions | Promoted listings have view counters, but they are totals not linked to anyone |
| Fingerprint or face | Checked by the phone. The app learns only yes or no |
| Contacts, calendar, SMS, email content, audio, video, health, web browsing, installed apps | The app has no permission or code for them |
| Race, religion, sexual orientation, credit score, other financial information | Never asked for. An identity document can show a date of birth or similar; that is declared under Files and docs |

Our server also records network addresses, browser or device type and sign-in times for security. Google's list has no separate type for these. We do not work out a location from the network address. The privacy policy mentions them.

## Why the answer to sharing is "No"

Google does not count companies that process data only on your behalf, or data people knowingly send to someone else, such as a guest's name to the host they book. On that reading nothing is shared.

| Company | Receives | Owner must confirm |
|---|---|---|
| Hosting, file storage and email companies | What they store or send for us | Their names, and that their terms make them processors |
| Flutterwave | Name, email address, amount and accommodation name, when a guest taps Pay | Nothing while payments are off, as in the first release. Before switching them on: that the agreement makes it a service provider |
| Google Firebase | Notification token, installation ID and notification text | Terms accepted in the Firebase console. Firebase also receives the app version, phone model and Android version ([its list](https://firebase.google.com/docs/android/play-data-disclosure)); it says that these are not linked to a user or device identifier |
| OpenStreetMap | Network address and map area viewed | It has no contract with us. It receives no name, account or exact position. If you prefer caution, answer that Approximate location is shared |
| The phone's address service, usually Google's | A place name or map position, when someone picks a place | – |
| WhatsApp | What the person sends, after tapping its button | – |

**OpenAI is not in this form.** Only the website's smart search uses it. The Android app does not. The privacy policy covers both, so it does mention OpenAI when that search is on.

## Must match

The [privacy policy](../../backend/api/resources/views/legal) says the same things in ordinary words. If you change one, change the other.
