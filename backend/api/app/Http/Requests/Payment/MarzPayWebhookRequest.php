<?php

namespace App\Http\Requests\Payment;

use App\Services\MarzPaySandboxGateway;
use Illuminate\Foundation\Http\FormRequest;

class MarzPayWebhookRequest extends FormRequest
{
    /** Rejects callbacks older than five minutes or not signed with the webhook secret, before the body is examined. */
    public function authorize(): bool
    {
        resolve(MarzPaySandboxGateway::class)->assertConfigured();
        $timestamp = $this->header('X-MarzPay-Timestamp', '');
        $signature = $this->header('X-MarzPay-Signature', '');
        abort_unless(ctype_digit($timestamp) && abs(now()->timestamp - (int) $timestamp) <= 300
            && preg_match('/\Av1=([a-f0-9]{64})\z/', $signature, $matches), 401);
        abort_unless(hash_equals(hash_hmac('sha256', $timestamp.'.'.$this->getContent(), config('marzpay.webhook_secret')), $matches[1]), 401);

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'event_type' => 'required|in:collection.completed,collection.failed,collection.cancelled',
            'transaction.uuid' => 'required|uuid', 'transaction.reference' => 'required|uuid',
            'transaction.status' => 'required|in:completed,failed,cancelled',
            'transaction.amount.raw' => 'required|integer|min:500|max:10000000',
            'transaction.amount.currency' => 'required|in:UGX', 'collection.mode' => 'required|in:sandbox',
        ];
    }
}
