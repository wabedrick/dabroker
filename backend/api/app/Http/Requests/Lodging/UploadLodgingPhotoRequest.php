<?php

namespace App\Http\Requests\Lodging;

use Illuminate\Foundation\Http\FormRequest;

class UploadLodgingPhotoRequest extends FormRequest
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
            'file' => ['required', 'file', 'mimes:jpg,jpeg,png,webp', 'max:10240'],
            'caption' => ['nullable', 'string', 'max:120'],
            'upload_id' => ['nullable', 'uuid'],
        ];
    }
}
