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
        'subscription_id', 'purpose', 'snapshot', 'refunded_minor',
        'promotion_property_id',
    ];

    protected $casts = ['amount_minor' => 'integer', 'verified_at' => 'datetime', 'snapshot' => 'array', 'refunded_minor' => 'integer'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }
}
