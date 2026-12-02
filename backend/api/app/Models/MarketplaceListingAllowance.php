<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class MarketplaceListingAllowance extends Model
{
    use HasUuids;

    protected $fillable = [
        'country_code', 'user_id', 'organization_id', 'listing_limit',
        'starts_at', 'ends_at', 'revoked_at',
    ];

    protected $casts = [
        'listing_limit' => 'integer',
        'starts_at' => 'datetime',
        'ends_at' => 'datetime',
        'revoked_at' => 'datetime',
    ];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }
}
