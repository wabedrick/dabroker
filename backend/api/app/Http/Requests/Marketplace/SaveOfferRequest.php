<?php

namespace App\Http\Requests\Marketplace;

use Illuminate\Foundation\Http\FormRequest;

class SaveOfferRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'kind' => 'required|in:owner_plan,property_promotion,booking_commission,professional_plan',
            'name' => 'required|string|max:120',
            'description' => 'nullable|string|max:1500',
            'price_minor' => 'required|integer|min:0|max:1000000000000',
            'annual_price_minor' => 'nullable|integer|min:0|max:1000000000000',
            'terms' => 'required|array',
            'terms.active_listings' => 'required_if:kind,owner_plan|integer|min:0|max:100000',
            'terms.monthly_boosts' => 'sometimes|integer|min:0|max:100000',
            'terms.staff_accounts' => 'sometimes|integer|min:0|max:100000',
            'terms.features' => 'sometimes|array|max:30',
            'terms.features.*' => 'string|max:80',
            'terms.trial_days' => 'sometimes|integer|min:0|max:365',
            'terms.grace_days' => 'sometimes|integer|min:0|max:365',
            'terms.discount_basis_points' => 'sometimes|integer|min:0|max:9900',
            'terms.discount_starts_at' => 'nullable|required_with:terms.discount_ends_at|date',
            'terms.discount_ends_at' => 'nullable|required_with:terms.discount_starts_at|date|after:terms.discount_starts_at',
            'terms.duration_days' => 'required_if:kind,property_promotion|integer|min:1|max:365',
            'terms.placement' => 'required_if:kind,property_promotion|in:search,featured,homepage',
            'terms.rate_basis_points' => 'required_if:kind,booking_commission|integer|min:0|max:10000',
            'active' => 'required|boolean',
        ];
    }
}
