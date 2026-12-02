<?php

namespace Database\Seeders;

use App\Models\MarketplaceOffer;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class UgandaMarketplaceSeeder extends Seeder
{
    public function run(): void
    {
        [$country, $currency] = ['UG', 'UGX'];
        DB::table('marketplace_countries')->insertOrIgnore([
            'code' => $country, 'name' => 'Uganda', 'currency' => $currency,
            'currency_symbol' => 'UGX', 'currency_decimals' => 0, 'active' => true,
            'created_at' => now(), 'updated_at' => now(),
        ]);

        foreach ([
            ['free-owner', 'Free Owner', 0, 3, 0, 0, ['basic_statistics']],
            ['owner-plus', 'Owner Plus', 10000, 10, 2, 0, ['advanced_statistics', 'enquiry_management']],
            ['professional-landlord', 'Professional Landlord', 25000, 30, 5, 0, ['landlord_management', 'financial_reports']],
            ['enterprise', 'Enterprise', 75000, 150, 15, 10, ['landlord_management', 'financial_reports', 'portfolio', 'branding', 'priority_support']],
        ] as [$code, $name, $price, $listings, $boosts, $staff, $features]) {
            MarketplaceOffer::firstOrCreate(['country_code' => $country, 'code' => $code], [
                'kind' => 'owner_plan', 'name' => $name, 'price_minor' => $price, 'active' => true,
                'terms' => ['active_listings' => $listings, 'monthly_boosts' => $boosts, 'staff_accounts' => $staff, 'features' => $features],
            ]);
        }
        foreach ([
            ['quick-boost', 'Quick Boost', 1000, 1, 'search'],
            ['weekend-boost', 'Weekend Boost', 2500, 3, 'search'],
            ['featured-property', 'Featured Property', 5000, 7, 'featured'],
            ['premium-promotion', 'Premium Promotion', 10000, 14, 'featured'],
            ['homepage-promotion', 'Homepage Promotion', 25000, 30, 'homepage'],
        ] as [$code, $name, $price, $days, $placement]) {
            MarketplaceOffer::firstOrCreate(['country_code' => $country, 'code' => $code], [
                'kind' => 'property_promotion', 'name' => $name, 'price_minor' => $price, 'active' => true,
                'terms' => ['duration_days' => $days, 'placement' => $placement],
            ]);
        }
        foreach ([
            ['basic-professional', 'Basic Professional', 0],
            ['professional-plus', 'Professional Plus', 15000],
            ['featured-professional', 'Featured Professional', 30000],
        ] as [$code, $name, $price]) {
            MarketplaceOffer::firstOrCreate(['country_code' => $country, 'code' => $code], [
                'kind' => 'professional_plan', 'name' => $name, 'price_minor' => $price,
                'active' => false, 'terms' => [],
            ]);
        }
        foreach ([
            ['budget-guest-house', 'Budget guest houses', 500],
            ['hotel-lodge', 'Hotels and lodges', 800],
            ['furnished-apartment', 'Furnished apartments', 800],
            ['luxury-accommodation', 'Luxury accommodation', 1000],
        ] as [$code, $name, $basisPoints]) {
            MarketplaceOffer::firstOrCreate(['country_code' => $country, 'code' => $code], [
                'kind' => 'booking_commission', 'name' => $name, 'price_minor' => 0, 'active' => false,
                'terms' => ['rate_basis_points' => $basisPoints],
            ]);
        }
    }
}
