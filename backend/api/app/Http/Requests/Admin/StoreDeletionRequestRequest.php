<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;

class StoreDeletionRequestRequest extends FormRequest
{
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
            'target_type' => 'required|in:user,property,lodging',
            'target_key' => 'required|string|max:64', 'reason' => 'required|string|min:5|max:1000',
        ];
    }
}
