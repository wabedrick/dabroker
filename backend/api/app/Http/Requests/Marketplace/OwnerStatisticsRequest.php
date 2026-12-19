<?php

namespace App\Http\Requests\Marketplace;

use Illuminate\Foundation\Http\FormRequest;

class OwnerStatisticsRequest extends FormRequest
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
            'country' => 'required|string|size:2', 'days' => 'sometimes|integer|min:1|max:365', 'organization' => 'nullable|uuid',
        ];
    }
}
