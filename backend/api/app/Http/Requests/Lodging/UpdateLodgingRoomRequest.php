<?php

namespace App\Http\Requests\Lodging;

use Illuminate\Foundation\Http\FormRequest;

class UpdateLodgingRoomRequest extends FormRequest
{
    /** Only the lodging's host may change its rooms. */
    public function authorize(): bool
    {
        $lodging = $this->route('lodging');
        abort_if($lodging->host_id !== $this->user()->id || $this->route('room')->lodging_id !== $lodging->id, 403, 'Unauthorized');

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
            'capacity' => 'nullable|integer|min:1',
            'quantity' => 'nullable|integer|min:1',
            'room_type' => 'nullable|string|max:100',
            'bed_type' => 'nullable|string|max:100',
            'features' => 'nullable|array',
            'description' => 'nullable|string',
            'is_available' => 'sometimes|boolean',
        ];
    }
}
