<?php

namespace Tests\Unit;

use App\Models\MarketplaceOffer;
use Tests\TestCase;

class MarketplaceDiscountTest extends TestCase
{
    public function test_discount_is_bounded_scheduled_and_uses_integer_minor_units(): void
    {
        $this->travelTo(\Carbon\Carbon::parse('2026-12-05T12:00:00Z'));
        $offer = new MarketplaceOffer(['kind' => 'owner_plan', 'price_minor' => 101, 'annual_price_minor' => 1001,
            'terms' => ['discount_basis_points' => 1250, 'discount_starts_at' => '2026-12-05T12:00:00Z', 'discount_ends_at' => '2026-12-06T12:00:00Z']]);
        $this->assertSame(89, $offer->quotedPrice());
        $this->assertSame(876, $offer->quotedPrice(true));
        $this->assertSame(89, $offer->toArray()['effective_price_minor']);
        $this->travel(1)->days();
        $this->assertSame(101, $offer->quotedPrice());
        $this->travelBack();
    }
}
