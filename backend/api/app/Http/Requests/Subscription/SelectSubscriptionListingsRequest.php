<?php

namespace App\Http\Requests\Subscription;

use Illuminate\Foundation\Http\FormRequest;

class SelectSubscriptionListingsRequest extends FormRequest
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
            'country' => 'required|string|size:2', 'organization' => 'nullable|uuid', 'properties' => 'present|array|max:1000', 'properties.*' => 'required|uuid|distinct',
        ];
    }
}
