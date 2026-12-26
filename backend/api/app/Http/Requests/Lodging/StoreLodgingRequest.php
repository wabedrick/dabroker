<?php

namespace App\Http\Requests\Lodging;

use App\Models\Lodging;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreLodgingRequest extends FormRequest
{
    /** A legacy account gets the review message before its input is checked. */
    public function authorize(): bool
    {
        abort_if($this->user()->hasLegacyListingRole(), 403, 'Complete the legacy account review before adding a lodging.');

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
            'title' => 'required|string|max:255',
            'type' => ['required', 'string', Rule::in(Lodging::TYPES)],
            'price_per_night' => 'required|numeric|min:0',
            'currency' => 'required|string|size:3',
            'max_guests' => 'required|integer|min:1',
            'total_rooms' => 'required|integer|min:1',
            'check_in_time' => 'sometimes|required|date_format:H:i',
            'description' => 'required|string',
            'address' => 'nullable|string',
            'city' => 'required|string',
            'state' => 'nullable|string',
            'country' => 'required|string',
            'postal_code' => 'nullable|string',
            'latitude' => 'nullable|numeric',
            'longitude' => 'nullable|numeric',
            'amenities' => 'nullable|array',
            'rules' => 'nullable|array',
        ];
    }

    /**
     * The lodging's own fields, without the retry key or the organization.
     *
     * @return array<string, mixed>
     */
    public function lodgingFields(): array
    {
        return $this->safe()->except(['client_request_id', 'organization']);
    }
}
