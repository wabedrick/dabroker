<?php

namespace App\Http\Requests\Lodging;

use Illuminate\Foundation\Http\FormRequest;

class StoreLodgingRoomRequest extends FormRequest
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
            'name' => 'required|string|max:255',
            'price' => 'required|numeric|min:0',
            'currency' => 'nullable|string|size:3',
            'capacity' => 'nullable|integer|min:1',
            'quantity' => 'nullable|integer|min:1',
            'room_type' => 'nullable|string|max:100',
            'bed_type' => 'nullable|string|max:100',
            'features' => 'nullable|array',
            'description' => 'nullable|string',
            'is_available' => 'nullable|boolean',
        ];
    }
}
