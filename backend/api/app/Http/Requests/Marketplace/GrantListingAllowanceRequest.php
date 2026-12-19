<?php

namespace App\Http\Requests\Marketplace;

use Illuminate\Foundation\Http\FormRequest;

class GrantListingAllowanceRequest extends FormRequest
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
            'country_code' => 'required|size:2|exists:marketplace_countries,code',
            'user_id' => 'nullable|required_without:organization_id|prohibits:organization_id|integer|exists:users,id',
            'organization_id' => 'nullable|required_without:user_id|prohibits:user_id|integer|exists:property_organizations,id',
            'listing_limit' => 'required|integer|min:1|max:100000',
            'starts_at' => 'required|date',
            'ends_at' => 'required|date|after:starts_at|after:now',
        ];
    }
}
