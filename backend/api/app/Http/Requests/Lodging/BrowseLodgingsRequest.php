<?php

namespace App\Http\Requests\Lodging;

use Illuminate\Foundation\Http\FormRequest;

class BrowseLodgingsRequest extends FormRequest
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
            'check_in' => 'nullable|required_with:check_out|date_format:Y-m-d|after_or_equal:today',
            'check_out' => 'nullable|required_with:check_in|date_format:Y-m-d|after:check_in',
            'guests' => 'nullable|integer|min:1|max:1000',
            'rooms_count' => 'nullable|integer|min:1|max:1000',
        ];
    }
}
