<?php

namespace App\Http\Requests\Rating;

use Illuminate\Foundation\Http\FormRequest;

class StoreRatingRequest extends FormRequest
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
            'rateable_type' => 'required|string|in:user,lodging',
            // Users are named by number, lodgings by public id.
            'rateable_id' => ['required', $this->input('rateable_type') === 'user' ? 'integer' : 'string'],
            'rating' => 'required|integer|min:1|max:5',
            'review' => 'nullable|string|max:1000',
        ];
    }
}
