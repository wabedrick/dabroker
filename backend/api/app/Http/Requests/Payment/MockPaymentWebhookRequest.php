<?php

namespace App\Http\Requests\Payment;

use App\Services\SubscriptionBillingService;
use Illuminate\Foundation\Http\FormRequest;

class MockPaymentWebhookRequest extends FormRequest
{
    use RefusesBadWebhookSignatures;

    /** Development-only events must be signed with the mock webhook secret within five minutes, before the body is examined. */
    public function authorize(): bool
    {
        resolve(SubscriptionBillingService::class)->assertSandbox();
        $secret = (string) config('marketplace.mock_webhook_secret');
        abort_unless(strlen($secret) >= 32, 503, 'The development webhook is not configured.');
        $timestamp = $this->header('X-Marketplace-Timestamp', '');
        if (! ctype_digit($timestamp) || abs(now()->timestamp - (int) $timestamp) > 300) {
            $this->refuse('missing_or_stale_timestamp');
        }
        $hash = hash_hmac('sha256', $timestamp.'.'.$this->getContent(), $secret);
        if (! hash_equals($hash, (string) $this->header('X-Marketplace-Signature', ''))) {
            $this->refuse('signature_mismatch');
        }

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'event_id' => 'required|string|max:180', 'payment' => 'required|uuid',
            'reference' => 'required|string|max:180', 'currency' => 'required|string|size:3',
            'amount_minor' => 'required|integer|min:1', 'status' => 'required|in:pending,paid,failed,cancelled',
        ];
    }

    protected function webhookProvider(): string
    {
        return 'mock';
    }
}
