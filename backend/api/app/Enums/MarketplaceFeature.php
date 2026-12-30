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

    /** Bought for use inside the app, so Google Play's own billing would have to sell it. */
    public function isDigitalPurchase(): bool
    {
        return in_array($this, [
            self::SubscriptionPurchases, self::PaidPropertyPromotions, self::IncludedPropertyBoosts,
            self::PropertyManagementSubscriptions, self::ProfessionalSubscriptions,
            self::PaidVerificationAssistance, self::CorporateAdvertising,
        ], true);
    }

    /** Off everywhere, and no feature flag can turn it on. */
    public function locked(): bool
    {
        return $this->isDigitalPurchase() && ! config('marketplace.digital_purchases_enabled');
    }

    public function defaultEnabled(): bool
    {
        return match ($this) {
            self::IncludedPropertyBoosts => ! $this->locked(),
            self::SubscriptionEnforcement => (bool) config('marketplace.owner_limits_enabled'),
            self::AccommodationCommissions => (bool) config('marketplace.booking_commission_enabled'),
            default => false,
        };
    }
}
