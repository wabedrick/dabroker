<?php

namespace App\Http\Requests\Property;

use App\Http\Requests\Property\Concerns\ValidatesListingDetails;
use App\Support\PropertyListingForm;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StorePropertyRequest extends FormRequest
{
    use ValidatesListingDetails;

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
            'client_request_id' => ['nullable', 'uuid'],
            'organization' => ['nullable', 'uuid'],
            'title' => ['required', 'string', 'max:150'],
            'type' => ['required', Rule::in(PropertyListingForm::TYPES)],
            'category' => ['required', 'in:sale,rent'],
            'price' => ['required', 'numeric', 'gt:0'],
            'currency' => ['required', 'string', 'size:3'],
            'house_age' => ['nullable', 'integer', 'min:0', 'max:200'],
            'address' => ['nullable', 'string', 'max:255'],
            'city' => ['required', 'string', 'max:120'],
            'state' => ['nullable', 'string', 'max:120'],
            'country' => ['required', 'string', 'max:120'],
            'postal_code' => ['nullable', 'string', 'max:20'],
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
            'amenities' => ['nullable', 'array'],
            'amenities.*' => ['string', 'max:50'],
            'metadata' => ['nullable', 'array'],
            'description' => ['nullable', 'string'],
            'available_from' => ['nullable', 'date'],
            'published_at' => ['nullable', 'date'],
            'video_url' => ['nullable', 'url:http,https', 'max:255'],
            'virtual_tour_url' => ['nullable', 'url:http,https', 'max:255'],
            'nearby_places' => ['nullable', 'array'],
            'nearby_places.*.name' => ['required', 'string', 'max:100'],
            'nearby_places.*.distance' => ['required', 'string', 'max:50'],
            'nearby_places.*.type' => ['required', 'string', 'max:50'],
            ...$this->listingDetailRules(),
        ];
    }

    /**
     * The listing's own fields, without the retry key or the organization.
     *
     * @return array<string, mixed>
     */
    public function listingFields(): array
    {
        return $this->safe()->except(['client_request_id', 'organization']);
    }
}
