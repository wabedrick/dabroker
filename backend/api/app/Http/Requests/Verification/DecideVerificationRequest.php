<?php

namespace App\Http\Requests\Verification;

use Illuminate\Foundation\Http\FormRequest;

class DecideVerificationRequest extends FormRequest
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
            'status' => 'required|in:under_review,approved,rejected,suspended',
            'reason' => 'required_if:status,rejected,suspended|nullable|string|max:1000',
            'location_confirmed' => 'sometimes|boolean',
            'inspected_on' => 'required_with:inspection_document|nullable|date_format:Y-m-d|before_or_equal:today',
            'inspection_document' => 'required_with:inspected_on|nullable|uuid',
        ];
    }
}
