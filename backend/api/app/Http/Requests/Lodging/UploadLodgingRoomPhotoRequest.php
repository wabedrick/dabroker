<?php

namespace App\Http\Requests\Lodging;

use Illuminate\Foundation\Http\FormRequest;

class UploadLodgingRoomPhotoRequest extends FormRequest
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
            'file' => 'required|file|mimes:jpg,jpeg,png,webp|max:10240',
            'caption' => 'nullable|string|max:255',
        ];
    }
}
