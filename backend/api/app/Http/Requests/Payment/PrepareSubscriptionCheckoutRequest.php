<?php

namespace App\Http\Requests\Payment;

use Illuminate\Foundation\Http\FormRequest;

class PrepareSubscriptionCheckoutRequest extends FormRequest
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
            'country' => 'required|string|size:2', 'plan' => 'required|string|max:50',
            'interval' => 'required|in:monthly,annual', 'organization' => 'nullable|uuid', 'idempotency_key' => 'required|uuid',
        ];
    }
}
