<?php

namespace App\Http\Requests\Property;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Facades\Gate;

class UploadPropertyRoomPhotoRequest extends FormRequest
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
            'file' => 'required|file|mimes:jpg,jpeg,png,webp|max:10240',
            'caption' => 'nullable|string|max:255',
        ];
    }
}
