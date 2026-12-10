<?php

namespace App\Http\Controllers\API;

use App\Contracts\VerifiedMarketplacePayment;
use App\Http\Controllers\Controller;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use App\Services\MarketplacePaymentService;
use App\Services\MockMarketplaceGateway;
use App\Services\SubscriptionBillingService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SubscriptionBillingController extends Controller
{
    public function adminIndex(Request $request)
    {
        $data = $request->validate(['status' => 'sometimes|in:pending,paid,failed,cancelled,partially_refunded,refunded']);
        $decimals = DB::table('marketplace_countries')->pluck('currency_decimals', 'currency');
        $items = MarketplacePaymentIntent::query()->when(isset($data['status']), fn ($q) => $q->where('status', $data['status']))
            ->latest('id')->paginate(20, ['public_id', 'purpose', 'provider', 'currency', 'amount_minor', 'refunded_minor', 'status', 'created_at'])
            ->through(fn ($payment) => [...$payment->toArray(), 'currency_decimals' => $decimals[$payment->currency] ?? null]);
        \App\Models\ModerationLog::create(['moderatable_type' => User::class, 'moderatable_id' => $request->user()->id,
            'performed_by' => $request->user()->id, 'action' => 'billing_records_viewed', 'meta' => $data]);

        return response()->json($items)->header('Cache-Control', 'private, no-store');
    }

    public function preparePromotion(Request $request, \App\Models\Property $property, \App\Services\PromotionBillingService $service)
    {
        $data = $request->validate(['package' => 'required|string|max:50', 'idempotency_key' => 'required|uuid', 'starts_at' => 'nullable|date']);
        $payment = $service->prepare($request->user(), $property, $data);

        return response()->json(['data' => $this->summary($payment)], $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function cancel(Request $request, MarketplacePaymentIntent $payment, SubscriptionBillingService $billing)
    {
        $billing->assertSandbox();
        abort_unless((int) $payment->user_id === (int) $request->user()->id && $payment->provider === 'mock', 403);
        DB::transaction(function () use ($payment): void {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $current = MarketplacePaymentIntent::whereKey($payment->id)->lockForUpdate()->firstOrFail();
            if ($current->status === 'cancelled') {
                return;
            }
            abort_unless($current->status === 'pending', 409, 'Only pending checkouts can be cancelled.');
            $current->update(['status' => 'cancelled']);
            app(SubscriptionBillingService::class)->applyVerifiedPayment($current);
        }, 3);

        return response()->noContent();
    }

    public function prepare(Request $request, SubscriptionBillingService $service)
    {
        $data = $request->validate([
            'country' => 'required|string|size:2', 'plan' => 'required|string|max:50',
            'interval' => 'required|in:monthly,annual', 'organization' => 'nullable|uuid', 'idempotency_key' => 'required|uuid',
        ]);
        $payment = $service->prepare($request->user(), $data);

        return response()->json(['data' => $this->summary($payment)], $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function show(Request $request, MarketplacePaymentIntent $payment)
    {
        abort_unless((int) $payment->user_id === (int) $request->user()->id, 403);

        return response()->json(['data' => $this->summary($payment)])->header('Cache-Control', 'private, no-store');
    }

    public function webhook(Request $request, SubscriptionBillingService $billing, MarketplacePaymentService $payments)
    {
        $billing->assertSandbox();
        $secret = (string) config('marketplace.mock_webhook_secret');
        abort_unless(strlen($secret) >= 32, 503, 'The development webhook is not configured.');
        $timestamp = $request->header('X-Marketplace-Timestamp', '');
        abort_unless(ctype_digit($timestamp) && abs(now()->timestamp - (int) $timestamp) <= 300, 401);
        $hash = hash_hmac('sha256', $timestamp.'.'.$request->getContent(), $secret);
        abort_unless(hash_equals($hash, $request->header('X-Marketplace-Signature', '')), 401);
        $data = $request->validate([
            'event_id' => 'required|string|max:180', 'payment' => 'required|uuid',
            'reference' => 'required|string|max:180', 'currency' => 'required|string|size:3',
            'amount_minor' => 'required|integer|min:1', 'status' => 'required|in:pending,paid,failed,cancelled',
        ]);
        $intent = MarketplacePaymentIntent::where('public_id', $data['payment'])->where('provider', 'mock')->firstOrFail();
        $digest = hash('sha256', $request->getContent());
        DB::transaction(function () use ($data, $intent, $digest, $payments): void {
            User::whereKey($intent->user_id)->lockForUpdate()->firstOrFail();
            $existing = DB::table('marketplace_payment_events')->where('provider', 'mock')->where('event_id', $data['event_id'])->first();
            if ($existing) {
                abort_unless($existing->payload_hash === $digest && (int) $existing->payment_id === (int) $intent->id, 409, 'Conflicting webhook replay.');

                return;
            }
            $outcome = new VerifiedMarketplacePayment($intent->public_id, $data['reference'], $data['currency'], (int) $data['amount_minor'], $data['status']);
            $payments->reconcile($intent, new MockMarketplaceGateway($outcome), $data['reference']);
            DB::table('marketplace_payment_events')->insert([
                'payment_id' => $intent->id, 'provider' => 'mock', 'event_id' => $data['event_id'],
                'payload_hash' => $digest, 'created_at' => now(), 'updated_at' => now(),
            ]);
        }, 3);

        return response()->noContent();
    }

    private function summary(MarketplacePaymentIntent $payment): array
    {
        return $payment->only(['public_id', 'purpose', 'amount_minor', 'currency', 'status', 'refunded_minor', 'verified_at', 'created_at'])
            + ['sandbox' => in_array($payment->provider, ['mock', 'marzpay_sandbox'], true), 'can_cancel' => $payment->provider === 'mock', 'receipt' => in_array($payment->status, ['paid', 'partially_refunded', 'refunded'], true) ? $payment->public_id : null,
                'purchase' => $payment->snapshot,
                'currency_decimals' => DB::table('marketplace_countries')->where('currency', $payment->currency)->value('currency_decimals'),
                'refunds' => DB::table('marketplace_refunds')->where('payment_id', $payment->id)
                    ->get(['public_id', 'amount_minor', 'reason', 'created_at'])];
    }

    public function refund(Request $request, MarketplacePaymentIntent $payment, \App\Services\MarketplaceRefundService $service)
    {
        $data = $request->validate(['idempotency_key' => 'required|uuid', 'amount_minor' => 'required|integer|min:1', 'reason' => 'required|string|max:500']);
        $refund = $service->refund($request->user(), $payment, $data);

        return response()->json(['data' => ['public_id' => $refund->public_id, 'amount_minor' => (int) $refund->amount_minor, 'sandbox' => true]]);
    }
}
