<?php

namespace App\Enums;

enum MarketplaceFeature: string
{
    case SubscriptionPurchases = 'subscription_purchases';
    case SubscriptionEnforcement = 'subscription_enforcement';
    case PaidPropertyPromotions = 'paid_property_promotions';
    case IncludedPropertyBoosts = 'included_property_boosts';
    case AccommodationCommissions = 'accommodation_commissions';
    case AccommodationPayments = 'accommodation_payments';
    case PropertyManagementSubscriptions = 'property_management_subscriptions';
    case RentCollection = 'rent_collection';
    case ProfessionalSubscriptions = 'professional_subscriptions';
    case ProfessionalCommissions = 'professional_commissions';
    case PaidVerificationAssistance = 'paid_verification_assistance';
    case CorporateAdvertising = 'corporate_advertising';

    public function defaultEnabled(): bool
    {
        return match ($this) {
            self::IncludedPropertyBoosts => true,
            self::SubscriptionEnforcement => (bool) config('marketplace.owner_limits_enabled'),
            self::AccommodationCommissions => (bool) config('marketplace.booking_commission_enabled'),
            default => false,
        };
    }
}
