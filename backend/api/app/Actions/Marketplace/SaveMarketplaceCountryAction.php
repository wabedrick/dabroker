<?php

namespace App\Actions\Marketplace;

use Illuminate\Support\Facades\DB;

/**
 * Adds a market or edits one. An existing market keeps its currency and
 * decimal places, because stored prices are counted in that currency.
 */
final class SaveMarketplaceCountryAction
{
    /** @param  array{name: string, currency: string, currency_symbol: string, currency_decimals: int, active: bool}  $data */
    public function __invoke(string $country, array $data): void
    {
        abort_unless(preg_match('/^[A-Za-z]{2}$/D', $country), 422);
        $code = strtoupper($country);
        DB::transaction(function () use ($code, $data): void {
            $market = DB::table('marketplace_countries')->where('code', $code)->lockForUpdate()->first();
            if ($market) {
                abort_if($market->currency !== $data['currency'] || (int) $market->currency_decimals !== (int) $data['currency_decimals'],
                    409, 'An existing market cannot change its currency denomination.');
                DB::table('marketplace_countries')->where('code', $code)->update([...$data, 'updated_at' => now()]);
            } else {
                DB::table('marketplace_countries')->insert(['code' => $code, ...$data, 'created_at' => now(), 'updated_at' => now()]);
            }
        });
    }
}
