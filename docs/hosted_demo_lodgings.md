# Add hosted demo lodgings

`HostedDemoLodgingSeeder` adds three approved, available fictional accommodations:

| Lodging | Example nightly room rate | Room category | Quantity | Guests per room |
| --- | --- | --- | --- | --- |
| DEMO: Kampala City Hotel | UGX 180,000 | Standard Double Room | 5 | 2 |
| DEMO: Entebbe Garden Guesthouse | UGX 120,000 | Garden Twin Room | 3 | 2 |
| DEMO: Jinja Riverside B&B | UGX 80,000 | Family Room | 4 | 4 |

The B&B rate is per room. Every lodging and room description
identifies it as a testing example. Coordinates, rates, and photographs are
illustrative. No verification, superhost, ownership review, ratings, or booking
records are fabricated. These are not real offers or travel arrangements.

## Run on the Droplet

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan db:seed --class=HostedDemoLodgingSeeder --force
```

Run only the named seeder. It does not run the default `DatabaseSeeder` or reset
the database. It needs no Faker/development dependencies and no new migration.
The `--force` option permits the explicitly requested seeder in production.
The [property demo seeder](hosted_demo_properties.md) is separate; this command
does not change the sample properties already added.

An isolated pending demo host uses a random undisclosed password and has no
verified email, phone, or administrative permissions. Existing accounts and
passwords are preserved. Listings and their initial room categories are created
in a transaction; an account/slug/room-ID conflict stops creation without leaving
partially created records.

Stable slugs identify sample lodgings on reruns. Rooms are created only with new
lodgings, so reruns preserve room names, rates, availability, and administrator
deletions. Deleted lodgings remain deleted; hidden lodgings remain hidden.

One illustrative Unsplash photo per lodging is downloaded with a 3-second
connection timeout and an 8-second request timeout, then attached to both the
lodging and its initial room category. Photos use the public disk independently
of private verification evidence storage. Download failures produce a warning but
keep the lodging and room records. Rerunning retries missing photos without
duplicating existing ones or adding images to rooms created by administrators.

For the default public local disk, ensure its storage link exists:

```bash
php artisan storage:link
```

If it already exists, leave it in place. The disk URL/`APP_URL` must use the hosted
HTTPS origin, and Nginx must serve Laravel's `public` directory and permit the
public storage link. Do not remove existing storage or media.

## Verify

```bash
php artisan tinker --execute='dump(["demo_lodgings" => \App\Models\Lodging::where("metadata->seed_source", "hosted-lodging-demo-v1")->count()]);'
```

Expect three demo lodgings. Refresh Lodgings in the mobile app or open:

`https://dabroker-staging.duckdns.org/api/v1/lodgings?search=DEMO`

Opening a sample's details should show its room category, UGX rate, guest
capacity, quantity, and photos. Its initial room quantity matches `total_rooms`.
The availability API should report those rooms available for unbooked dates.

Automated checks use an isolated in-memory test database with fake photo downloads
and storage:

```bash
php vendor/bin/phpunit tests/Feature/HostedDemoLodgingSeederTest.php tests/Feature/HostedDemoPropertySeederTest.php
```

They cover public browse/details, images, inventory/availability, type/city
filters, safe reruns, preservation of existing data and edits/deletions, recovery
from failed photo downloads, conflict rollback, and both seeders running together.
They do not add records to the hosted database.

## Rules JSON compatibility

The public lodging API returns `rules` as a list of strings, for example
`["No smoking"]`, or null when no rules are stored. Older records may contain
boolean objects such as `{"no_smoking":true,"no_pets":false}`. The API converts
enabled flags to readable text and leaves the database values unchanged. New
demo records use the list format. Rerunning the seeder is unnecessary to fix old
records and intentionally does not overwrite existing listing data.

Flutter accepts both formats and serializes rules as a list. This avoids the
`Map<String, dynamic> is not a subtype of List<dynamic>?` parsing error when
reading an older API response or cached data. Deploy the backend response fix and
refresh the list; rebuild/restart Flutter to also get client compatibility.

Hostels and apartments are now listed only under Properties. The public lodging API hides legacy records of these types and rejects new lodging submissions and bookings for them. Existing records, rooms, and bookings remain available to hosts/admins; they are not automatically moved between tables. Relisting a real property requires a separate property listing with its sale/rental details.

On older installations, rerunning this seeder adds the new Jinja B&B without deleting or overwriting the previous demo hostel or its rooms/bookings. The old hostel is hidden from public lodging browsing.
