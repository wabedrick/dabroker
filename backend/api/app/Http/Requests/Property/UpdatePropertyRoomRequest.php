<?php

namespace App\Http\Requests\Property;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Facades\Gate;

class UpdatePropertyRoomRequest extends FormRequest
{
    /** Only someone allowed to edit the property may change its rooms. */
    public function authorize(): bool
    {
        Gate::authorize('update', $this->route('property'));
        abort_if($this->route('room')->property_id !== $this->route('property')->id, 404);

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'name' => 'sometimes|required|string|max:255',
            'price' => 'sometimes|required|numeric|min:0',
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
