<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class MarketplaceSubscription extends Model
{
    use HasUuids;

    protected $guarded = ['id', 'public_id'];

    protected $hidden = ['id', 'user_id', 'organization_id'];

    protected $casts = [
        'price_minor' => 'integer', 'terms' => 'array',
        'starts_at' => 'datetime', 'ends_at' => 'datetime', 'grace_ends_at' => 'datetime',
        'trial_started_at' => 'datetime', 'cancelled_at' => 'datetime',
        'reminder_sent_at' => 'datetime',
    ];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function organization()
    {
        return $this->belongsTo(PropertyOrganization::class, 'organization_id');
    }

    public function payment()
    {
        return $this->hasOne(MarketplacePaymentIntent::class, 'subscription_id');
    }

    public function scopeEntitled($query)
    {
        return $query->whereIn('status', ['trialing', 'active'])
            ->where('starts_at', '<=', now())->where('grace_ends_at', '>', now());
    }
}
