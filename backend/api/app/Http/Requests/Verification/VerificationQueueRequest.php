<?php

namespace App\Http\Requests\Verification;

use Illuminate\Foundation\Http\FormRequest;

class VerificationQueueRequest extends FormRequest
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
            'status' => 'nullable|in:pending,under_review,approved,rejected,expired,suspended',
            'kind' => 'nullable|in:identity,ownership,organization,authorization',
            'property' => 'nullable|uuid|prohibits:lodging', 'lodging' => 'nullable|uuid|prohibits:property',
        ];
    }
}
