<?php

namespace App\Http\Controllers\API;

use App\Actions\Payment\HandleMarzPayCallbackAction;
use App\Actions\Payment\PrepareMarzPayCheckoutAction;
use App\Actions\Payment\VerifyMarzPayCheckoutAction;
use App\Http\Controllers\Controller;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use App\Services\MarzPaySandboxGateway;
use Illuminate\Http\Request;

class MarzPaySandboxController extends Controller
{
    public function prepare(Request $request, MarzPaySandboxGateway $gateway, PrepareMarzPayCheckoutAction $prepare)
    {
        $gateway->assertConfigured();
        $data = $request->validate([
            'country' => 'required|in:UG', 'plan' => 'required|string|max:50',
            'interval' => 'required|in:monthly,annual', 'organization' => 'nullable|uuid',
            'idempotency_key' => 'required|uuid', 'phone_number' => ['required', 'string', 'regex:/^\+256[0-9]{9}$/D'],
        ]);
        [$payment, $checkout] = $prepare($request->user(), $data);

        return $this->summary($payment->fresh(), $checkout->fresh(), $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function verify(Request $request, MarketplacePaymentIntent $payment, MarzPaySandboxGateway $gateway, VerifyMarzPayCheckoutAction $verify)
    {
        $gateway->assertConfigured();
        abort_unless((int) $payment->user_id === (int) $request->user()->id, 403);
        abort_unless($payment->provider === $gateway->name(), 409, 'This is not a MarzPay sandbox checkout.');
        $data = $request->validate(['transaction_uuid' => 'nullable|uuid']);
        [$verified, $checkout] = $verify($payment, $data['transaction_uuid'] ?? null);

        return $this->summary($verified, $checkout->fresh());
    }

    public function webhook(Request $request, MarzPaySandboxGateway $gateway, HandleMarzPayCallbackAction $handle)
    {
        $gateway->assertConfigured();
        $this->assertSigned($request);
        $data = $request->validate([
            'event_type' => 'required|in:collection.completed,collection.failed,collection.cancelled',
            'transaction.uuid' => 'required|uuid', 'transaction.reference' => 'required|uuid',
            'transaction.status' => 'required|in:completed,failed,cancelled',
            'transaction.amount.raw' => 'required|integer|min:500|max:10000000',
            'transaction.amount.currency' => 'required|in:UGX', 'collection.mode' => 'required|in:sandbox',
        ]);
        $handle($data);

        return response()->json(['received' => true]);
    }

    /** Rejects callbacks older than five minutes or not signed with the webhook secret. */
    private function assertSigned(Request $request): void
    {
        $timestamp = $request->header('X-MarzPay-Timestamp', '');
        $signature = $request->header('X-MarzPay-Signature', '');
        abort_unless(ctype_digit($timestamp) && abs(now()->timestamp - (int) $timestamp) <= 300
            && preg_match('/\Av1=([a-f0-9]{64})\z/', $signature, $matches), 401);
        abort_unless(hash_equals(hash_hmac('sha256', $timestamp.'.'.$request->getContent(), config('marzpay.webhook_secret')), $matches[1]), 401);
    }

    private function summary(MarketplacePaymentIntent $payment, MarzPaySandboxCheckout $checkout, int $status = 200)
    {
        return response()->json(['data' => [
            ...$payment->only(['public_id', 'amount_minor', 'currency', 'status']),
            'provider' => 'marzpay_sandbox', 'sandbox' => true,
            'merchant_reference' => $checkout->merchant_reference, 'transaction_uuid' => $checkout->transaction_uuid,
            'request_state' => $checkout->request_state,
        ]], $status)->header('Cache-Control', 'private, no-store');
    }
}
