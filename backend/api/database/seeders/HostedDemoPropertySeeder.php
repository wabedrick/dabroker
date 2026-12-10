<?php

namespace Database\Seeders;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use RuntimeException;
use Throwable;

/** Additive hosted fixtures: no Faker, admin seeding, or reusable demo password. */
class HostedDemoPropertySeeder extends Seeder
{
    private const SOURCE = 'hosted-demo-v1';

    public function run(): void
    {
        $examples = [
            [
                'slug' => 'hosted-demo-kampala-apartment',
                'title' => 'DEMO: Kampala Apartment for Rent',
                'type' => 'house', 'category' => 'rent', 'city' => 'Kampala',
                'state' => 'Central Region', 'price' => 1500000, 'size' => 100,
                'latitude' => 0.3476, 'longitude' => 32.5825,
                'amenities' => ['parking', 'water', 'security'], 'subtype' => 'apartment',
                'image' => 'https://images.unsplash.com/photo-1522708323590-d24dbb6b0267?w=800&q=80&fm=jpg',
            ],
            [
                'slug' => 'hosted-demo-entebbe-family-home',
                'title' => 'DEMO: Entebbe Family Home for Sale',
                'type' => 'house', 'category' => 'sale', 'city' => 'Entebbe',
                'state' => 'Central Region', 'price' => 450000000, 'size' => 220,
                'latitude' => 0.0512, 'longitude' => 32.4637,
                'amenities' => ['parking', 'water', 'garden'], 'subtype' => 'standalone',
                'image' => 'https://images.unsplash.com/photo-1568605114967-8130f3a36994?w=800&q=80&fm=jpg',
            ],
            [
                'slug' => 'hosted-demo-jinja-plot',
                'title' => 'DEMO: Jinja Residential Plot for Sale',
                'type' => 'land', 'category' => 'sale', 'city' => 'Jinja',
                'state' => 'Eastern Region', 'price' => 120000000, 'size' => 450,
                'latitude' => 0.4479, 'longitude' => 33.2026,
                'amenities' => ['road_access', 'water'], 'subtype' => 'plot',
                'image' => 'https://images.unsplash.com/photo-1500382017468-9049fed747ef?w=800&q=80&fm=jpg',
            ],
        ];

        $properties = DB::transaction(function () use ($examples): array {
            $owner = User::firstOrCreate(['email' => 'hosted.demo@example.com'], [
                'name' => 'DaBroker Demo Listings', 'password' => Str::random(64),
                'status' => 'pending', 'preferred_role' => 'seller',
                'metadata' => ['seed_source' => self::SOURCE],
            ]);
            if (($owner->metadata['seed_source'] ?? null) !== self::SOURCE) {
                throw new RuntimeException('The hosted demo owner email is already used by another account. No listings were added.');
            }

            $properties = [];
            foreach ($examples as $example) {
                // Include deleted records so reruns do not restore listings removed by an administrator.
                $property = Property::withTrashed()->firstOrCreate([
                    'owner_id' => $owner->id, 'slug' => $example['slug'],
                ], [
                    ...array_diff_key($example, array_flip(['image', 'subtype'])),
                    'country' => 'Uganda', 'currency' => 'UGX', 'size_unit' => 'sqm',
                    'house_age' => $example['type'] === 'land' ? null : 3,
                    'status' => PropertyStatus::Approved, 'is_available' => true,
                    'approved_at' => now(), 'published_at' => now(),
                    'description' => 'DEMO LISTING FOR TESTING ONLY. This is a fictional example, not an actual property offer. Prices and photos are illustrative. Do not send payments or arrange a viewing.',
                    'metadata' => ['seed_source' => self::SOURCE, 'is_demo' => true, 'subtype' => $example['subtype']],
                ]);
                if (($property->metadata['seed_source'] ?? null) !== self::SOURCE) {
                    throw new RuntimeException('A demo slug conflicts with an existing listing. No listings were added.');
                }
                $properties[] = $property;
            }

            return $properties;
        });

        foreach ($properties as $index => $property) {
            if ($property->trashed() || $property->getMedia('gallery')->isNotEmpty()) {
                continue;
            }
            try {
                $response = Http::connectTimeout(3)->timeout(8)->get($examples[$index]['image'])->throw();
                $property->addMediaFromString($response->body())
                    ->usingFileName($property->slug.'.jpg')
                    ->withCustomProperties(['caption' => 'Illustrative demo photo; not the actual property.'])
                    ->toMediaCollection('gallery', 'public');
            } catch (Throwable $error) {
                $this->command?->warn('Photo unavailable for '.$property->title.'. Listings are saved; rerun this seeder to retry the photo.');
            }
        }

        $created = count(array_filter($properties, fn (Property $property) => $property->wasRecentlyCreated));
        $this->command?->info("Hosted demo properties: {$created} added. Existing accounts and listings were preserved.");
    }
}
