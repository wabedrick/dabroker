<?php

namespace App\Http\Requests\Lodging;

use App\Rules\MaxDateRange;
use Illuminate\Foundation\Http\FormRequest;

class SetLodgingAvailabilityRequest extends FormRequest
{
    /** Only the lodging's host may change it. */
    public function authorize(): bool
    {
        abort_if($this->route('lodging')->host_id !== $this->user()->id, 403, 'Unauthorized');

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'start_date' => 'required|date',
            'end_date' => ['required', 'date', 'after_or_equal:start_date', new MaxDateRange($this->input('start_date'))],
            'is_available' => 'required|boolean',
            'price_override' => 'nullable|numeric|min:0',
        ];
    }
}
