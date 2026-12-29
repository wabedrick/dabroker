# Access for Google's reviewers

For the owner, who prepares the accounts and fills in **App content → App access** in Play Console. **Never write a password in this file or anywhere in Git.** Keep them in a password manager and in Play Console only.

[Google requires](https://support.google.com/googleplay/android-developer/answer/15748846) sign-in details that always work, can be reused, need no one-time code, work from any country, and come with instructions in English.

## No bypass is needed

Only administrators get an emailed code when they sign in. Guests, owners and hosts use an email address and password, as often as they like and from any phone (`ReviewerSignInTest`). Once an account's email is confirmed, a reviewer needs no code. So nothing was added to the server, and no account skips a check.

Never give reviewers an administrator account. In Play Console, say that staff tools exist and are not part of the public app.

## Accounts to prepare

Use the live server, and email addresses the owner controls.

| Account | Role chosen at sign-up | Prepare it with |
|---|---|---|
| Guest | Buyer | One saved listing, one message to the owner account, one booking request the host has confirmed |
| Property owner | Seller | One real approved property and one waiting for approval |
| Accommodation host | Host | One real approved accommodation with a room, and the guest's booking |
| Spare guest | Buyer | Nothing. For testing account deletion |

For each account:

1. Register in the app and enter the emailed code yourself.
2. Agree to the terms, once the policy pages are published.
3. Sign out, wait a day, and sign in on another phone. No code should be asked for.

Listings need the usual checks. Use a real property of the owner, with real documents, and have staff approve it the normal way. Do not approve invented documents, and do not leave listings titled "DEMO:" in the live app.

Bidding needs an approved identity. Either a team member completes the identity check on the guest account with their own document, or the instructions say that bidding opens after an identity check. Do not let reviewers win a real auction: use a property the owner is willing to withdraw.

## Text to paste into Play Console

> DaBroker is a property and accommodation marketplace in Uganda. Browsing needs no account.
>
> To sign in: open Profile, tap Sign In, enter the email address and password. No one-time code is needed.
>
> Guest account: search, open a listing, save it, message the owner, and see a booking under Bookings.
> Property owner account: Profile, My properties. New listings from owners we have not checked wait for staff approval, so they do not appear in search at once.
> Accommodation host account: Profile, My lodgings and Guest reservations.
> Spare account: Profile, Delete account. This removes it permanently, so please use only this account.
>
> Reporting: the menu on a listing, person, message or review. Blocking: a person's page or a conversation. Blocked people are listed under Profile.
> Bidding in an auction needs an identity check by our staff. The guest account's status: [approved / not approved].
> Paying for stays: [not offered yet / opens Flutterwave's page. Please do not pay].

Enter one set of details for each account. Replace the text in square brackets.

## While the app is under review, and after

- Do not change the passwords, suspend the accounts or delete their listings.
- Ten wrong passwords lock an account for 15 minutes. It then opens by itself.
- If the spare account was deleted, register a new one before the next review.
- Sign in with every account before each release. Google can check again at any time.

## Still to do

The accounts do not exist yet. The live server must be updated first, and the owner must supply the addresses and listings.
