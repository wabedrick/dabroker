<?php

namespace App\Http\Requests\Property;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Facades\Gate;

class StorePropertyRoomRequest extends FormRequest
{
    /** Only someone allowed to edit the property may change it. */
    public function authorize(): bool
    {
        Gate::authorize('update', $this->route('property'));

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'name' => 'required|string|max:255',
            'price' => 'required|numeric|min:0',
            'currency' => 'nullable|string|size:3',
            'features' => 'nullable|array',
            'is_available' => 'boolean',
            'description' => 'nullable|string',
            'capacity' => 'nullable|integer|min:1',
            'quantity' => 'nullable|integer|min:1',
            'room_type' => 'nullable|string|max:255',
            'bed_type' => 'nullable|string|max:255',
        ];
    }
}
