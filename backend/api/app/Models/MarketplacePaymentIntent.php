<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class MarketplacePaymentIntent extends Model
{
    use HasUuids;

    protected $fillable = [
        'user_id', 'booking_id', 'idempotency_key', 'provider', 'provider_reference',
        'amount_minor', 'currency', 'status', 'verified_at',
    ];

    protected $casts = ['amount_minor' => 'integer', 'verified_at' => 'datetime'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }
}
