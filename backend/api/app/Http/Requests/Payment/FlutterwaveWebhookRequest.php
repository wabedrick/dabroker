<?php

namespace App\Http\Requests\Payment;

use Illuminate\Foundation\Http\FormRequest;

class FlutterwaveWebhookRequest extends FormRequest
{
    use RefusesBadWebhookSignatures;

    /** Flutterwave repeats the secret hash from its dashboard in this header. It does not sign the body. */
    public function authorize(): bool
    {
        $expected = (string) config('flutterwave.webhook_hash');
        abort_if($expected === '', 503);
        if (! hash_equals($expected, (string) $this->header('verif-hash'))) {
            $this->refuse($this->hasHeader('verif-hash') ? 'signature_mismatch' : 'missing_stale_or_malformed');
        }

        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [];
    }

    protected function webhookProvider(): string
    {
        return 'flutterwave';
    }
}
