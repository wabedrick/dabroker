# Add hosted demo properties

`HostedDemoPropertySeeder` adds three clearly labeled fictional listings:

| Listing | Category | Example price |
| --- | --- | --- |
| DEMO: Kampala Apartment for Rent | Rent | UGX 1,500,000 |
| DEMO: Entebbe Family Home for Sale | Sale | UGX 450,000,000 |
| DEMO: Jinja Residential Plot for Sale | Sale | UGX 120,000,000 |

The descriptions explicitly identify these as testing examples, with illustrative
prices, coordinates, and photos. They are approved and available so they appear
in public browsing. No identity/ownership review or verification badge is created.

The seeder adds an isolated pending demo owner with a random, undisclosed password
and no verified email, phone, or administrative permissions. It does not run
`DemoAdminSeeder`, change existing accounts, reset passwords, or reset/delete data.
It uses explicit model data rather than Faker or development-only factories.

## Run on the Droplet

The owner has requested demo data on the hosted database. Run only this specific
seeder, rather than the default `DatabaseSeeder`, which also seeds administrators:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan db:seed --class=HostedDemoPropertySeeder --force
```

`--force` permits this explicitly requested seeder in Laravel's production
environment. It does not reset the database. No new migration is needed.

The script downloads one illustrative photo per property from Unsplash over HTTPS,
with a 3-second connection timeout and an 8-second request timeout. Photo failures
produce a warning while keeping the property records. Rerun the same seeder to
retry missing photos. Photos go to the public disk, independently of private
storage configured for verification evidence. With the default public local disk,
ensure the public storage link exists:

```bash
php artisan storage:link
```

An existing-link message is harmless; do not remove existing storage or media.
The public disk URL/`APP_URL` must point to the hosted HTTPS origin. Nginx must
serve Laravel's `public` directory and permit the public storage link.

Reruns use stable listing slugs and do not duplicate photos or properties, replace
existing content, restore deleted samples, or make administrator-hidden samples
available again. A reserved account/slug conflict stops the transaction instead
of changing unrelated data. Keep any existing Git changes if `git pull` refuses
to proceed; do not reset the checkout.

## Verify

```bash
php artisan tinker --execute='dump(["demo_properties" => \App\Models\Property::where("metadata->seed_source", "hosted-demo-v1")->count()]);'
```

Expect three properties on the first run and zero additional properties on a
second run. Refresh the mobile property list or open:

`https://dabroker-staging.duckdns.org/api/v1/properties?country=Uganda`

Automated regression check, run against the isolated in-memory test database:

```bash
php vendor/bin/phpunit tests/Feature/HostedDemoPropertySeederTest.php
```

The tests fake photo downloads and storage. They check public visibility, photos,
safe reruns, preserved existing data, deleted/hidden listings, conflict handling,
and recovery from failed photo downloads. They do not add records to the Droplet.
