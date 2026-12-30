# Store listing

For the person filling in Play Console. Every feature named here exists in the app. Read the text again before each release.

## Text

**App name** (8 of 30): `DaBroker`

**Short description** (76 of 80):

```text
Find property for sale or rent and places to stay in Uganda. Message owners.
```

**Full description** (1,567 of 4,000):

```text
DaBroker helps you find property and places to stay in Uganda, and helps owners and hosts reach people who are looking.

FIND A PLACE
• Browse houses, apartments, land and other property for sale or rent
• Browse hotels, guesthouses and other accommodation, with rooms and nightly prices
• Search by place, or tap to use your location and see what is nearby
• Narrow results with filters, or look at listings on a map
• Save listings and compare properties side by side

DEAL WITH PEOPLE, NOT GUESSWORK
• Message owners in the app
• See whether our staff have checked an owner's identity
• Read guests' reviews of places to stay

BOOK A STAY
• Choose your dates and a room, and send a booking request
• Follow the booking and get a notification when the host answers
• Open your recent bookings without internet, protected by your phone's own lock

AUCTIONS
• Follow live property auctions
• Bid once our staff have checked your identity

FOR OWNERS AND HOSTS
• List property or accommodation with photos and a map position
• Manage rooms, prices, dates and check-in times
• Answer enquiries and booking requests in one place

SAFETY
• New owners and accommodation are checked before their listings appear
• Report listings, photos, messages, reviews and people
• Block anyone you do not want to hear from
• Delete your account and data yourself, at any time

You can browse without an account. You need one to message, book, bid or list. DaBroker is for people aged 18 and over.

DaBroker connects people. Visit a property and check its papers before you pay for it.
```

**Release notes** (283 of 500):

```text
First release of DaBroker on Google Play.
• Property for sale and rent, and places to stay, in Uganda
• Maps, filters, saved listings and comparison
• Messages with owners, booking requests and property auctions
• Tools for owners and hosts
• Reporting, blocking and account deletion
```

Left out on purpose:

- **Paying for stays in the app** is off for the first release, and untested with real Flutterwave payments. Once it works, add "Pay for confirmed stays with mobile money or card".
- **Owner plans and paid boosts** are hidden.
- **Smart search** exists only on the website.

## Details

| Field | Value |
|---|---|
| Category | House and Home. Google's description of it includes apartment search and real estate. Travel and Local is the alternative if accommodation becomes the main business |
| Tags, up to five | Choose from Play Console's list. Look for real estate, property rental, accommodation and hotel booking. The list was not visible to us, so the exact names may differ |
| Developer name | Wabwiire Edrick, an independent developer. Do not name a company |
| Contact email | **Owner to supply.** The same as `SUPPORT_EMAIL` on the server |
| Website | **Owner to supply** |
| Privacy policy | `https://<production address>/privacy-policy` |
| Account deletion | `https://<production address>/delete-account` |
| Support page | `https://<production address>/support` |
| Contains ads | No |
| Target age | 18 and over |

Google rejects links that do not open. The privacy policy page shows its text only after the owner approves it ([DEPLOYMENT.md](DEPLOYMENT.md)).

## Graphics

Limits are from [Google's page](https://support.google.com/googleplay/android-developer/answer/9866151).

| Asset | Google asks for | State |
|---|---|---|
| Icon | 512 × 512, 32-bit PNG, up to 1,024 KB | Ready: [icon-512.png](graphics/icon-512.png) |
| Feature graphic | 1024 × 500, JPEG or 24-bit PNG without transparency | Ready: [feature-graphic-1024x500.png](graphics/feature-graphic-1024x500.png) |
| Phone screenshots | 2 to 8, JPEG or 24-bit PNG, 320 to 3,840 px a side, the long side at most 2.3 times the short one | **To do.** Four or more at 1080 × 1920 or larger can also be recommended by Google |

Alt text: "DaBroker logo, a silver house and map pin on green" and "DaBroker logo beside the words Find your next place".

**The icon.** The project's picture, `mobile_app/broker_app/assets/dabroker_icon.png`, does not suit Google Play as it is. It shows the logo as a small tile with a shadow on a pale background, and Google rounds the corners itself. `icon-512.png` is the same tile, filling the square. The icon on the phone still comes from the original, so it shows a thin pale edge. Changing it to match is a small job, but it changes how the installed app looks, so the owner should decide.

## Taking the screenshots

Use the real app with real listings. None have been taken yet, because the server's listings are marked "DEMO:".

1. Wait until the live server has a few real, approved listings whose owners agree to appear.
2. Sign in as the reviewer guest account. Never show a real person's name, phone number, email address or messages.
3. Use the light theme, a full battery and signal, and no notification icons.
4. Take these with the phone's own buttons, or `adb exec-out screencap -p > 1.png`:

   1. Home
   2. Property search with filters used
   3. A property's page
   4. The map
   5. An accommodation's page with rooms
   6. A booking
   7. Comparison of two properties
   8. An auction

5. Do not add phone frames, prices, "best" or "number 1", or features the app does not have.

The test phone, a Galaxy A10s, gives 720 × 1520. Google accepts that, but a phone with a 1080-pixel screen is needed for recommendations.
