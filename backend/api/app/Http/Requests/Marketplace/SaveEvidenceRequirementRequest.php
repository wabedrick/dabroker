<?php

namespace App\Http\Requests\Marketplace;

use Illuminate\Foundation\Http\FormRequest;

class SaveEvidenceRequirementRequest extends FormRequest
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
            'kind' => 'required|in:property,lodging',
            'listing_type' => ['required', 'string', 'max:50', 'regex:/^(?:\*|[a-z0-9][a-z0-9 _-]*)$/D'],
            'minimum_documents' => 'required|integer|between:1,4',
            'instructions' => 'required|string|max:1500',
            'accepted_evidence' => 'sometimes|nullable|array|max:20',
            'accepted_evidence.*' => 'required|string|distinct|max:120',
        ];
    }
}
