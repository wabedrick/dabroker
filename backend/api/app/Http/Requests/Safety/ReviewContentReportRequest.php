<?php

namespace App\Http\Requests\Safety;

use App\Actions\Safety\ReviewContentReportAction;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class ReviewContentReportRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'status' => ['required', 'in:under_review,resolved,dismissed'],
            'resolution' => ['nullable', 'required_if:status,resolved,dismissed', 'string', 'max:1000'],
            'action' => ['nullable', Rule::in(ReviewContentReportAction::ACTIONS)],
        ];
    }
}
