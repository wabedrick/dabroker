<?php

namespace App\Actions\Marketplace;

use App\Models\MarketplaceOffer;
use App\Models\ModerationLog;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/** Creates or edits an offer in one market. Saves and audits only real changes. */
final class SaveMarketplaceOfferAction
{
    private const FIELDS = ['kind', 'name', 'description', 'price_minor', 'annual_price_minor', 'terms', 'active'];

    /** @param  array<string, mixed>  $data  validated offer fields */
    public function __invoke(User $administrator, string $country, string $code, array $data): MarketplaceOffer
    {
        $country = strtoupper($country);
        abort_unless(DB::table('marketplace_countries')->where('code', $country)->exists(), 404);
        abort_unless(preg_match('/^[a-z0-9-]{1,50}$/D', $code), 422);

        return DB::transaction(function () use ($administrator, $country, $code, $data) {
            // Serialize creation and edits within the market, including previously absent offers.
            abort_unless(DB::table('marketplace_countries')->where('code', $country)->lockForUpdate()->first(), 404);
            $offer = MarketplaceOffer::firstOrNew(['country_code' => $country, 'code' => $code]);
            $before = $offer->only(self::FIELDS);
            $offer->fill($data);
            if ($offer->isDirty()) {
                $offer->save();
                ModerationLog::create([
                    'moderatable_type' => MarketplaceOffer::class, 'moderatable_id' => $offer->id,
                    'performed_by' => $administrator->id, 'action' => 'marketplace_offer_updated',
                    'old_values' => $before, 'new_values' => $offer->only(self::FIELDS),
                    'meta' => ['country_code' => $country, 'code' => $code],
                ]);
            }

            return $offer;
        }, 3);
    }
}
