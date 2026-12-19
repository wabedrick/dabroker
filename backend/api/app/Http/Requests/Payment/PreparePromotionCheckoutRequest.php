<?php

namespace App\Http\Requests\Payment;

use Illuminate\Foundation\Http\FormRequest;

class PreparePromotionCheckoutRequest extends FormRequest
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
            'package' => 'required|string|max:50', 'idempotency_key' => 'required|uuid', 'starts_at' => 'nullable|date',
        ];
    }
}
