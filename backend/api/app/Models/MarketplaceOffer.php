<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class MarketplaceOffer extends Model
{
    protected $fillable = ['country_code', 'code', 'kind', 'name', 'description', 'price_minor', 'annual_price_minor', 'terms', 'active'];

    protected $casts = ['price_minor' => 'integer', 'annual_price_minor' => 'integer', 'terms' => 'array', 'active' => 'boolean'];

    protected $hidden = ['id', 'created_at', 'updated_at'];

    protected $appends = ['effective_price_minor', 'effective_annual_price_minor', 'available_features'];

    public function getAvailableFeaturesAttribute(): array
    {
        return $this->kind === 'owner_plan' ? \App\Services\OwnerPlanBenefits::available($this->terms ?? [], $this->code) : [];
    }

    public function quotedPrice(bool $annual = false): ?int
    {
        $price = $annual ? $this->annual_price_minor : $this->price_minor;
        if ($price === null || $this->kind !== 'owner_plan') {
            return $price;
        }
        $terms = $this->terms ?? [];
        $rate = (int) ($terms['discount_basis_points'] ?? 0);
        if ($rate <= 0 || $rate > 9900 || empty($terms['discount_starts_at']) || empty($terms['discount_ends_at'])) {
            return $price;
        }
        try {
            $start = \Carbon\Carbon::parse($terms['discount_starts_at']);
            $end = \Carbon\Carbon::parse($terms['discount_ends_at']);
        } catch (\Throwable $exception) {
            return $price;
        }
        if (now()->lt($start) || now()->gte($end)) {
            return $price;
        }

        // Integer calculation rounds the discount down, never charging fractional minor units.
        return $price - intdiv($price * $rate, 10000);
    }

    public function getEffectivePriceMinorAttribute(): ?int
    {
        return $this->quotedPrice();
    }

    public function getEffectiveAnnualPriceMinorAttribute(): ?int
    {
        return $this->quotedPrice(true);
    }
}
