<?php

namespace App\Http\Requests\Property;

use Illuminate\Foundation\Http\FormRequest;

class ReviewPropertyReportRequest extends FormRequest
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
            'status' => 'required|in:under_review,resolved,dismissed',
            'resolution' => 'required_if:status,resolved,dismissed|nullable|string|max:1000',
        ];
    }
}
