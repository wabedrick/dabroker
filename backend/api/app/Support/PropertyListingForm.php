<?php

namespace App\Support;

class PropertyListingForm
{
    public const TYPES = ['house', 'apartment', 'land', 'commercial', 'office', 'studio', 'warehouse', 'rental', 'hostel', 'bank_property'];

    public const DETAILS = [
        'bedrooms' => ['integer', 'min:0', 'max:1000'],
        'bathrooms' => ['integer', 'min:0', 'max:1000'],
        'floor_number' => ['integer', 'min:0', 'max:200'],
        'building_name' => ['string', 'max:150'],
        'land_use' => ['in:residential,commercial,agricultural,industrial,mixed_use,other'],
        'tenure' => ['in:freehold,leasehold,mailo,customary,other,unknown'],
        'title_status' => ['in:available,pending,not_available,unknown'],
        'rent_period' => ['in:weekly,monthly,yearly'],
        'min_lease_months' => ['integer', 'min:1', 'max:1200'],
        'security_deposit' => ['numeric', 'min:0'],
        'commercial_use' => ['in:retail,office,mixed,industrial,hospitality,other'],
        'office_layout' => ['in:open_plan,partitioned,shared'],
        'ceiling_height' => ['numeric', 'gt:0', 'max:100'],
        'loading_access' => ['in:truck,light_vehicle,none'],
        'guest_capacity' => ['integer', 'min:1', 'max:10000'],
        'asset_type' => ['in:house,apartment,land,commercial,office,studio,warehouse,hostel'],
        'bank_name' => ['string', 'max:150'],
        'bank_reference' => ['string', 'max:100'],
        'sale_method' => ['in:direct_sale,auction'],
        'auction_date' => ['date'],
    ];

    public static function assetType(string $type, array $metadata): string
    {
        return $type === 'bank_property'
            ? (is_string($metadata['asset_type'] ?? null) ? $metadata['asset_type'] : 'house')
            : $type;
    }

    /** Field => required; hidden fields are deliberately absent. */
    public static function fields(string $type, string $category, array $metadata): array
    {
        $asset = self::assetType($type, $metadata);
        $fields = match ($asset) {
            'land' => ['land_use' => true],
            'apartment', 'studio' => ['bathrooms' => true, 'floor_number' => true, 'building_name' => false],
            'commercial' => ['commercial_use' => true, 'bathrooms' => false],
            'office' => ['office_layout' => true, 'bathrooms' => false],
            'warehouse' => ['ceiling_height' => true, 'loading_access' => true, 'bathrooms' => false],
            'hostel' => ['guest_capacity' => true, 'bathrooms' => true],
            default => ['bedrooms' => true, 'bathrooms' => true],
        };
        if ($asset === 'apartment') {
            $fields = ['bedrooms' => true, ...$fields];
        }
        $fields += $category === 'rent'
            ? ['rent_period' => true, 'min_lease_months' => true, 'security_deposit' => false]
            : ['tenure' => true, 'title_status' => true];
        if ($type === 'bank_property') {
            $fields += ['asset_type' => true, 'bank_name' => true, 'bank_reference' => true, 'sale_method' => true];
            if (($metadata['sale_method'] ?? null) === 'auction') {
                $fields['auction_date'] = true;
            }
        }

        return $fields;
    }

    public static function cleanMetadata(string $type, string $category, array $metadata): array
    {
        $fields = self::fields($type, $category, $metadata);
        foreach (array_keys(self::DETAILS) as $key) {
            if (! array_key_exists($key, $fields)) {
                unset($metadata[$key]);
            }
        }

        return $metadata;
    }
}
