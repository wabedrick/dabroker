# Account notifications

Every signed-in account has an in-app notification inbox. The app shows it as the **Activity** tab, the first tab of Notifications, and the notification badge counts its unread entries.

## API

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/notifications?page=N` | The account's notifications, newest first, 20 per page |
| POST | `/api/v1/notifications/{id}/read` | Mark one notification read (only the account's own) |
| POST | `/api/v1/notifications/read-all` | Mark all of the account's notifications read |
| GET | `/api/v1/notifications/counters` | Now includes `unread_notifications` |

Each entry has the same shape: `id`, `type` (e.g. `booking.confirmed`), `title`, `body`, `target` (`{kind, id}` or null), `read_at` and `created_at`. Rows stored before this change (new booking, booking status, new enquiry, enquiry reply, subscription reminder) are mapped to the same shape when listed.

New events use `App\Notifications\AccountNotification`. `AccountNotification::send()` and `::staff()` deliver only after the surrounding database transaction commits, so a rolled-back change never leaves a notification behind.

## Who is told what

| Event | Recipient | Type |
|---|---|---|
| Booking requested | Host | `booking.requested` (existing) |
| Host confirms / declines / cancels / completes a booking | Guest | `booking.confirmed`, `booking.declined`, `booking.cancelled_by_host`, `booking.completed` |
| Guest cancels a booking | Host | `booking.cancelled_by_guest` |
| Enquiry received | Listing owner | `inquiry.received` (existing) |
| Reply in a conversation | The other party | `inquiry.reply` (existing) |
| New bid | Seller | `auction.bid_received` |
| Outbid | The previous highest bidder (not when raising your own bid) | `auction.outbid` |
| Auction ends | Seller (`auction.sold` or `auction.ended_unsold`) and winner (`auction.won`) | |
| Listing approved / rejected | Property owner or lodging host | `listing.approved`, `listing.rejected` (includes the reason) |
| Listing submitted for review | Active admins and super admins (not the submitter) | `listing.submitted` |
| Verification evidence submitted | Active admins and super admins (not the submitter) | `verification.submitted` |
| Verification decision | Applicant | `verification.under_review`, `.approved`, `.rejected`, `.suspended` |
| In-person verification by a super admin | Owner or host | `verification.approved` |
| Payment confirmed / failed | Payer | `payment.paid`, `payment.failed` |
| Subscription period ending | Subscriber | `subscription_renewal` (existing) |
| Added to / removed from an organization's staff | That staff member | `organization.member_added`, `organization.member_removed` |
| Deletion requested | Super admins (not the requester) | `moderation.deletion_requested` |
| Deletion decided | The admin who requested it | `moderation.deletion_approved`, `moderation.deletion_rejected` |
| Listing reported | Active admins and super admins (not the reporter) | `moderation.report` |

People are not notified about their own actions. Repeated or idempotent requests (a retried listing creation, re-adding an existing staff member, a duplicate report) do not notify twice.

## App tabs

Notifications shows **Activity** first, then lists that match what the account can do:

- Everyone: **My chats** (conversations they started), **Bookings**.
- Property owners and hosts: **Enquiries** (received).
- Hosts: **Reservations**.
- Property owners: **Interested buyers** (people who saved their properties). Other accounts see **Favourites** (their own saved properties).

Tapping an Activity entry marks it read and opens its target: a booking, conversation, property, lodging, auction, verification, billing, subscriptions, organizations or the relevant admin review queue. The server still checks access on every screen.

## Deployment

The app's Activity tab needs the updated backend: against an older server it shows "Could not load your activity", while the other tabs keep working. No database migration is required (the `notifications` table already exists), and the new notifications are written immediately, not queued. On the Droplet:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Then install the updated app (`mobile_app/broker_app/tool/install_device_release.ps1 -Device <device-id>`). No deployment was performed from the development session.

## Checks

- Backend: 10 new notification feature tests (inbox shape and read state, bookings, listing decisions, bids, auction closing, verification, deletions, organizations, reports, lodging submissions). The booking test fails against the previous code. The full backend suite shows no new failures: the remaining failures also occur on the previous code. They come from the local PHP lacking the GD extension (photo upload tests) and one browser sign-in session test.
- App: 14 new tests (repository, controller, list parsing, badge, role tabs, opening a target) and the full suite (762 tests) pass.

## Not included

- **Push notifications to the phone.** The app stores device tokens, but nothing on the server sends push messages, and Firebase is not configured for Android (`google-services.json` is absent). Delivering inbox entries as phone notifications needs a Firebase project and server credentials.
- Email copies are unchanged: only enquiry replies send email (subject to the account's preferences).
