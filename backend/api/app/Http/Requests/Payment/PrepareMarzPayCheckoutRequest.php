<?php

namespace App\Http\Requests\Payment;

use App\Services\MarzPaySandboxGateway;
use Illuminate\Foundation\Http\FormRequest;

class PrepareMarzPayCheckoutRequest extends FormRequest
{
    /** Refused while the MarzPay sandbox is switched off or not configured. */
    public function authorize(): bool
    {
        resolve(MarzPaySandboxGateway::class)->assertConfigured();

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'country' => 'required|in:UG', 'plan' => 'required|string|max:50',
            'interval' => 'required|in:monthly,annual', 'organization' => 'nullable|uuid',
            'idempotency_key' => 'required|uuid', 'phone_number' => ['required', 'string', 'regex:/^\+256[0-9]{9}$/D'],
        ];
    }
}
