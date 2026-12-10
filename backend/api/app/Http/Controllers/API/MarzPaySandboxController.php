<?php

namespace App\Http\Controllers\API;

use App\Contracts\VerifiedMarketplacePayment;
use App\Http\Controllers\Controller;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use App\Models\User;
use App\Services\MarketplacePaymentService;
use App\Services\MarzPaySandboxGateway;
use App\Services\SubscriptionBillingService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class MarzPaySandboxController extends Controller
{
    public function prepare(Request $request, MarzPaySandboxGateway $gateway, SubscriptionBillingService $billing)
    {
        $gateway->assertConfigured();
        $data = $request->validate([
            'country' => 'required|in:UG', 'plan' => 'required|string|max:50',
            'interval' => 'required|in:monthly,annual', 'organization' => 'nullable|uuid',
            'idempotency_key' => 'required|uuid', 'phone_number' => ['required', 'string', 'regex:/^\+256[0-9]{9}$/D'],
        ]);
        [$payment, $checkout] = DB::transaction(function () use ($request, $data, $billing) {
            // The billing service locks the buyer until both records are committed.
            $payment = $billing->prepare($request->user(), $data, 'marzpay_sandbox');
            abort_unless($payment->currency === 'UGX' && $payment->amount_minor >= 500 && $payment->amount_minor <= 10000000,
                422, 'Choose a Uganda plan priced between UGX 500 and UGX 10,000,000.');
            $checkout = MarzPaySandboxCheckout::firstOrCreate(['payment_id' => $payment->id], [
                'merchant_reference' => (string) Str::uuid(),
                'phone_hash' => MarzPaySandboxGateway::phoneHash($data['phone_number']),
            ]);
            abort_unless(hash_equals($checkout->phone_hash, MarzPaySandboxGateway::phoneHash($data['phone_number'])), 409, 'This retry key belongs to a different payment number.');

            return [$payment, $checkout];
        }, 3);
        // Never hold database locks while waiting for a provider response.
        $gateway->initiate($payment, $checkout, $data['phone_number']);

        return $this->summary($payment->fresh(), $checkout->fresh(), $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function verify(Request $request, MarketplacePaymentIntent $payment, MarzPaySandboxGateway $gateway, MarketplacePaymentService $payments)
    {
        $gateway->assertConfigured();
        abort_unless((int) $payment->user_id === (int) $request->user()->id, 403);
        abort_unless($payment->provider === $gateway->name(), 409, 'This is not a MarzPay sandbox checkout.');
        $data = $request->validate(['transaction_uuid' => 'nullable|uuid']);
        $checkout = MarzPaySandboxCheckout::where('payment_id', $payment->id)->firstOrFail();
        $reference = $data['transaction_uuid'] ?? $checkout->transaction_uuid;
        abort_unless($reference, 409, 'No provider transaction was confirmed. Await a signed callback or find the transaction UUID by merchant reference in MarzPay; do not resubmit the collection.');
        $outcome = $gateway->verify($payment, $reference);
        $verified = $this->reconcileVerified($payment, $checkout, $reference, $outcome, $payments);

        return $this->summary($verified, $checkout->fresh());
    }

    public function webhook(Request $request, MarzPaySandboxGateway $gateway, MarketplacePaymentService $payments)
    {
        $gateway->assertConfigured();
        $timestamp = $request->header('X-MarzPay-Timestamp', '');
        $signature = $request->header('X-MarzPay-Signature', '');
        abort_unless(ctype_digit($timestamp) && abs(now()->timestamp - (int) $timestamp) <= 300
            && preg_match('/\Av1=([a-f0-9]{64})\z/', $signature, $matches), 401);
        abort_unless(hash_equals(hash_hmac('sha256', $timestamp.'.'.$request->getContent(), config('marzpay.webhook_secret')), $matches[1]), 401);
        $data = $request->validate([
            'event_type' => 'required|in:collection.completed,collection.failed,collection.cancelled',
            'transaction.uuid' => 'required|uuid', 'transaction.reference' => 'required|uuid',
            'transaction.status' => 'required|in:completed,failed,cancelled',
            'transaction.amount.raw' => 'required|integer|min:500|max:10000000',
            'transaction.amount.currency' => 'required|in:UGX', 'collection.mode' => 'required|in:sandbox',
        ]);
        abort_unless($data['event_type'] === 'collection.'.$data['transaction']['status'], 409, 'Conflicting sandbox event status.');
        $checkout = MarzPaySandboxCheckout::where('merchant_reference', $data['transaction']['reference'])->firstOrFail();
        $payment = MarketplacePaymentIntent::findOrFail($checkout->payment_id);
        abort_unless($payment->provider === $gateway->name() && $payment->amount_minor === (int) $data['transaction']['amount']['raw'], 409, 'Sandbox event amount mismatch.');
        $reference = $data['transaction']['uuid'];
        $eventId = $reference.':'.$data['event_type'];
        $digest = hash('sha256', json_encode([$checkout->merchant_reference, $reference, $data['event_type'], $payment->amount_minor, 'UGX', 'sandbox']));
        // Independently query MarzPay outside the transaction; signed callbacks alone
        // cannot grant access. Reconciliation rechecks local state under buyer locks.
        $outcome = $gateway->verify($payment, $reference);
        $expected = match ($data['transaction']['status']) {
            'completed' => 'paid', 'failed' => 'failed', 'cancelled' => 'cancelled',
        };
        abort_unless($outcome->status === $expected, 409, 'MarzPay has not confirmed this sandbox event.');
        DB::transaction(function () use ($payment, $checkout, $reference, $eventId, $digest, $outcome, $payments, $gateway) {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $existing = DB::table('marketplace_payment_events')->where('provider', $gateway->name())->where('event_id', $eventId)->first();
            if ($existing) {
                abort_unless((int) $existing->payment_id === (int) $payment->id && $existing->payload_hash === $digest, 409, 'Conflicting sandbox callback replay.');

                return;
            }
            $this->reconcileVerified($payment, $checkout, $reference, $outcome, $payments);
            DB::table('marketplace_payment_events')->insert([
                'payment_id' => $payment->id, 'provider' => $gateway->name(), 'event_id' => $eventId,
                'payload_hash' => $digest, 'created_at' => now(), 'updated_at' => now(),
            ]);
        }, 3);

        return response()->json(['received' => true]);
    }

    private function reconcileVerified(MarketplacePaymentIntent $payment, MarzPaySandboxCheckout $checkout,
        string $reference, VerifiedMarketplacePayment $outcome, MarketplacePaymentService $payments): MarketplacePaymentIntent
    {
        return DB::transaction(function () use ($payment, $checkout, $reference, $outcome, $payments) {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $current = MarzPaySandboxCheckout::whereKey($checkout->id)->lockForUpdate()->firstOrFail();
            abort_if($current->transaction_uuid !== null && $current->transaction_uuid !== $reference, 409, 'Sandbox transaction reference mismatch.');
            // The outcome was independently read from MarzPay before taking locks.
            $verified = $payments->reconcile($payment, new \App\Services\VerifiedMarzPaySandboxGateway($outcome), $reference);
            $current->update(['transaction_uuid' => $reference, 'request_state' => 'submitted']);

            return $verified;
        }, 3);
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
