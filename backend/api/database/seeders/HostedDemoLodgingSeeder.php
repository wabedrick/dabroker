<?php

namespace Database\Seeders;

use App\Models\Lodging;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use RuntimeException;
use Throwable;

/** Additive hosted lodging fixtures, independent of Faker and administrator seeders. */
class HostedDemoLodgingSeeder extends Seeder
{
    private const SOURCE = 'hosted-lodging-demo-v1';

    public function run(): void
    {
        $examples = [
            [
                'slug' => 'hosted-demo-kampala-hotel', 'title' => 'DEMO: Kampala City Hotel',
                'type' => 'hotel', 'city' => 'Kampala', 'state' => 'Central Region',
                'price_per_night' => 180000, 'max_guests' => 2, 'total_rooms' => 5,
                'latitude' => 0.3476, 'longitude' => 32.5825,
                'amenities' => ['wifi', 'parking', 'breakfast'],
                'room' => ['public_id' => '1b0e0001-2180-4ce6-8e76-27ba54ee0001',
                    'name' => 'DEMO: Standard Double Room', 'room_type' => 'double', 'bed_type' => 'double'],
                'image' => 'https://images.unsplash.com/photo-1522708323590-d24dbb6b0267?w=800&q=80&fm=jpg',
            ],
            [
                'slug' => 'hosted-demo-entebbe-guesthouse', 'title' => 'DEMO: Entebbe Garden Guesthouse',
                'type' => 'guesthouse', 'city' => 'Entebbe', 'state' => 'Central Region',
                'price_per_night' => 120000, 'max_guests' => 2, 'total_rooms' => 3,
                'latitude' => 0.0512, 'longitude' => 32.4637,
                'amenities' => ['wifi', 'parking', 'garden'],
                'room' => ['public_id' => '1b0e0002-2180-4ce6-8e76-27ba54ee0002',
                    'name' => 'DEMO: Garden Twin Room', 'room_type' => 'twin', 'bed_type' => 'twin'],
                'image' => 'https://images.unsplash.com/photo-1568605114967-8130f3a36994?w=800&q=80&fm=jpg',
            ],
            [
                'slug' => 'hosted-demo-jinja-hostel', 'title' => 'DEMO: Jinja Backpackers Hostel',
                'type' => 'hostel', 'city' => 'Jinja', 'state' => 'Eastern Region',
                'price_per_night' => 80000, 'max_guests' => 4, 'total_rooms' => 4,
                'latitude' => 0.4479, 'longitude' => 33.2026,
                'amenities' => ['wifi', 'kitchen', 'parking'],
                'room' => ['public_id' => '1b0e0003-2180-4ce6-8e76-27ba54ee0003',
                    'name' => 'DEMO: Four Guest Bunk Room', 'room_type' => 'dormitory', 'bed_type' => 'bunk'],
                'image' => 'https://images.unsplash.com/photo-1600585154340-be6161a56a0c?w=800&q=80&fm=jpg',
            ],
        ];

        $lodgings = DB::transaction(function () use ($examples): array {
            $host = User::firstOrCreate(['email' => 'hosted.lodging.demo@example.com'], [
                'name' => 'DaBroker Demo Stays', 'password' => Str::random(64),
                'status' => 'pending', 'preferred_role' => 'host',
                'metadata' => ['seed_source' => self::SOURCE],
            ]);
            if (($host->metadata['seed_source'] ?? null) !== self::SOURCE) {
                throw new RuntimeException('The hosted demo lodging email is already used by another account. No lodgings were added.');
            }

            $lodgings = [];
            foreach ($examples as $example) {
                $lodging = Lodging::withTrashed()->firstOrCreate([
                    'host_id' => $host->id, 'slug' => $example['slug'],
                ], [
                    ...array_diff_key($example, array_flip(['image', 'room'])),
                    'country' => 'Uganda', 'currency' => 'UGX',
                    'status' => 'approved', 'is_available' => true,
                    'approved_at' => now(), 'published_at' => now(),
                    'description' => 'DEMO LODGING FOR TESTING ONLY. This is a fictional example, not an actual accommodation offer. Rates, coordinates, and photos are illustrative. Do not make real payments or travel arrangements.',
                    'rules' => ['no_smoking' => true],
                    'metadata' => ['seed_source' => self::SOURCE, 'is_demo' => true],
                ]);
                if (($lodging->metadata['seed_source'] ?? null) !== self::SOURCE) {
                    throw new RuntimeException('A demo lodging slug conflicts with an existing listing. No lodgings were added.');
                }
                // Rooms are created atomically with a new lodging. Reruns preserve edits and deletions.
                if ($lodging->wasRecentlyCreated) {
                    $lodging->rooms()->create([
                        ...$example['room'], 'price' => $example['price_per_night'], 'currency' => 'UGX',
                        'capacity' => $example['max_guests'], 'quantity' => $example['total_rooms'],
                        'features' => $example['amenities'], 'is_available' => true,
                        'description' => 'DEMO ROOM FOR TESTING ONLY. The nightly rate covers one room, not one bed. Do not make real payments or travel arrangements.',
                    ]);
                }
                $lodgings[] = $lodging;
            }

            return $lodgings;
        });

        foreach ($lodgings as $index => $lodging) {
            if ($lodging->trashed()) {
                continue;
            }
            // Only attach sample photos to the seeded room, never to rooms added by an administrator.
            $room = $lodging->rooms()->where('public_id', $examples[$index]['room']['public_id'])->first();
            $targets = array_filter([$lodging, $room], fn ($model) => $model && $model->getMedia('gallery')->isEmpty());
            if (! $targets) {
                continue;
            }
            try {
                $photo = Http::connectTimeout(3)->timeout(8)->get($examples[$index]['image'])->throw()->body();
                foreach ($targets as $target) {
                    $target->addMediaFromString($photo)
                        ->usingFileName($lodging->slug.'.jpg')
                        ->withCustomProperties(['caption' => 'Illustrative demo photo; not the actual accommodation.'])
                        ->toMediaCollection('gallery', 'public');
                }
            } catch (Throwable $error) {
                $this->command?->warn('Photo unavailable for '.$lodging->title.'. Lodgings and rooms are saved; rerun this seeder to retry the photo.');
            }
        }

        $created = count(array_filter($lodgings, fn (Lodging $lodging) => $lodging->wasRecentlyCreated));
        $this->command?->info("Hosted demo lodgings: {$created} added. Existing accounts, properties, lodgings, and rooms were preserved.");
    }
}
