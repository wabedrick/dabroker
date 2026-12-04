<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class ListingPromotion extends Model
{
    use HasUuids;
    protected $guarded = ['id', 'public_id'];
    protected $hidden = ['id', 'user_id', 'property_id', 'subscription_id', 'payment_id', 'idempotency_key'];
    protected $casts = ['terms' => 'array', 'starts_at' => 'datetime', 'ends_at' => 'datetime', 'allowance_month' => 'date',
        'impressions' => 'integer', 'views' => 'integer', 'enquiries' => 'integer'];
    public function uniqueIds(): array { return ['public_id']; }
    public function property() { return $this->belongsTo(Property::class); }
    public function subscription() { return $this->belongsTo(MarketplaceSubscription::class, 'subscription_id'); }
    public function payment() { return $this->belongsTo(MarketplacePaymentIntent::class, 'payment_id'); }
    public function scopeFunded($query)
    {
        return $query->where(fn ($q) => $q->whereNull('subscription_id')->orWhereHas('subscription', fn ($s) => $s->where('status', '!=', 'refunded')))
            ->where(fn ($q) => $q->whereNull('payment_id')->orWhereHas('payment', fn ($p) => $p->whereIn('status', ['paid', 'partially_refunded'])));
    }
    public function scopeCurrent($query)
    {
        return $query->funded()->where('starts_at', '<=', now())->where('ends_at', '>', now())
            ->whereHas('property', fn ($property) => $property->whereColumn('properties.owner_id', 'listing_promotions.user_id')
                ->where(fn ($scope) => $scope->whereNull('listing_promotions.subscription_id')->orWhereExists(
                    \Illuminate\Support\Facades\DB::table('marketplace_subscriptions')->selectRaw('1')
                        ->whereColumn('marketplace_subscriptions.id', 'listing_promotions.subscription_id')
                        ->where(fn ($match) => $match->whereColumn('marketplace_subscriptions.organization_id', 'properties.property_organization_id')
                            ->orWhere(fn ($personal) => $personal->whereNull('marketplace_subscriptions.organization_id')->whereNull('properties.property_organization_id')))
                )));
    }
}
