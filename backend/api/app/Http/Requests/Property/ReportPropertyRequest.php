<?php

namespace App\Http\Requests\Property;

use App\Enums\PropertyStatus;
use App\Models\ContentReport;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class ReportPropertyRequest extends FormRequest
{
    /** Only live listings can be reported; anything else is a 404. */
    public function authorize(): bool
    {
        abort_unless($this->route('property')->status === PropertyStatus::Approved, 404);

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'reason' => ['required', Rule::in([...ContentReport::REASONS, 'ownership'])],
            'details' => 'nullable|string|max:1500',
        ];
    }
}
