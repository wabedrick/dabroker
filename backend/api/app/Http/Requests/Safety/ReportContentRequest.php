<?php

namespace App\Http\Requests\Safety;

use App\Models\ContentReport;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class ReportContentRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        $numbered = in_array($this->input('type'), ['user', 'review'], true);

        return [
            'type' => ['required', Rule::in(ContentReport::SUBJECTS)],
            'id' => ['bail', 'required', $numbered ? 'integer' : 'uuid'],
            'reason' => ['required', Rule::in(ContentReport::REASONS)],
            'details' => ['nullable', 'string', 'max:1500', 'required_if:reason,other'],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return ['details.required_if' => 'Tell us what is wrong.'];
    }
}
