<?php

namespace App\Http\Requests\Lodging;

use App\Models\Lodging;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateLodgingRequest extends FormRequest
{
    /** Only the lodging's host may change it. */
    public function authorize(): bool
    {
        abort_if($this->route('lodging')->host_id !== $this->user()->id, 403, 'Unauthorized');

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'title' => 'sometimes|string|max:255',
            'type' => ['sometimes', 'string', Rule::in(Lodging::TYPES)],
            'price_per_night' => 'sometimes|numeric|min:0',
            'currency' => 'sometimes|string|size:3',
            'max_guests' => 'sometimes|integer|min:1',
            'total_rooms' => 'sometimes|integer|min:1',
            'check_in_time' => 'sometimes|required|date_format:H:i',
            'description' => 'sometimes|string',
            'address' => 'nullable|string',
            'city' => 'sometimes|string',
            'state' => 'nullable|string',
            'country' => 'sometimes|string',
            'postal_code' => 'nullable|string',
            'latitude' => 'nullable|numeric',
            'longitude' => 'nullable|numeric',
            'amenities' => 'nullable|array',
            'rules' => 'nullable|array',
            'is_available' => 'sometimes|boolean',
        ];
    }
}
