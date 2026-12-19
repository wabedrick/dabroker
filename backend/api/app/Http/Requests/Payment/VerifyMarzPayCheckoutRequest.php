<?php

namespace App\Http\Requests\Payment;

use App\Services\MarzPaySandboxGateway;
use Illuminate\Foundation\Http\FormRequest;

class VerifyMarzPayCheckoutRequest extends FormRequest
{
    /** Only the buyer may verify their own MarzPay checkout. */
    public function authorize(): bool
    {
        resolve(MarzPaySandboxGateway::class)->assertConfigured();
        $payment = $this->route('payment');
        abort_unless((int) $payment->user_id === (int) $this->user()->id, 403);
        abort_unless($payment->provider === resolve(MarzPaySandboxGateway::class)->name(), 409, 'This is not a MarzPay sandbox checkout.');

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'transaction_uuid' => 'nullable|uuid',
        ];
    }
}
