<?php

namespace App\Http\Requests\Verification;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class SubmitVerificationRequest extends FormRequest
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
            'kind' => 'required|in:identity,property,lodging,organization,authorization',
            'subject' => 'required_unless:kind,identity|nullable|uuid',
            'employee_id' => 'required_if:kind,authorization|integer',
            'consent' => 'accepted',
            'consent_version' => [Rule::requiredIf(config('marketplace.consent_version', 'v1') !== 'v1'), 'string', Rule::in([config('marketplace.consent_version', 'v1')])],
            'notes' => 'nullable|string|max:1500',
            'documents' => 'required|array|min:1|max:4',
            'documents.*' => 'required|file|mimes:pdf,jpg,jpeg,png|max:5120',
        ];
    }
}
