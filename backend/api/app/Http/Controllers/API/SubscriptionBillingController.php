<?php

namespace App\Http\Controllers\API;

use App\Actions\Payment\CancelMockCheckoutAction;
use App\Actions\Payment\HandleMockPaymentEventAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Payment\ListPaymentsRequest;
use App\Http\Requests\Payment\MockPaymentWebhookRequest;
use App\Http\Requests\Payment\PreparePromotionCheckoutRequest;
use App\Http\Requests\Payment\PrepareSubscriptionCheckoutRequest;
use App\Http\Requests\Payment\RefundPaymentRequest;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use App\Services\SubscriptionBillingService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SubscriptionBillingController extends Controller
{
    public function adminIndex(ListPaymentsRequest $request)
    {
        $data = $request->validated();
        $decimals = DB::table('marketplace_countries')->pluck('currency_decimals', 'currency');
        $items = MarketplacePaymentIntent::query()->when(isset($data['status']), fn ($q) => $q->where('status', $data['status']))
            ->latest('id')->paginate(20, ['public_id', 'purpose', 'provider', 'currency', 'amount_minor', 'refunded_minor', 'status', 'created_at'])
            ->through(fn ($payment) => [...$payment->toArray(), 'currency_decimals' => $decimals[$payment->currency] ?? null]);
        \App\Models\ModerationLog::create(['moderatable_type' => User::class, 'moderatable_id' => $request->user()->id,
            'performed_by' => $request->user()->id, 'action' => 'billing_records_viewed', 'meta' => $data]);

        return response()->json($items)->header('Cache-Control', 'private, no-store');
    }

    public function preparePromotion(PreparePromotionCheckoutRequest $request, \App\Models\Property $property, \App\Services\PromotionBillingService $service)
    {
        $data = $request->validated();
        $payment = $service->prepare($request->user(), $property, $data);

        return response()->json(['data' => $this->summary($payment)], $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function cancel(Request $request, MarketplacePaymentIntent $payment, CancelMockCheckoutAction $cancel)
    {
        $cancel($request->user(), $payment);

        return response()->noContent();
    }

    public function prepare(PrepareSubscriptionCheckoutRequest $request, SubscriptionBillingService $service)
    {
        $data = $request->validated();
        $payment = $service->prepare($request->user(), $data);

        return response()->json(['data' => $this->summary($payment)], $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function show(Request $request, MarketplacePaymentIntent $payment)
    {
        abort_unless((int) $payment->user_id === (int) $request->user()->id, 403);

        return response()->json(['data' => $this->summary($payment)])->header('Cache-Control', 'private, no-store');
    }

    public function webhook(MockPaymentWebhookRequest $request, HandleMockPaymentEventAction $handle)
    {
        $data = $request->validated();
        $handle($data, hash('sha256', $request->getContent()));

        return response()->noContent();
    }

    private function summary(MarketplacePaymentIntent $payment): array
    {
        return $payment->only(['public_id', 'purpose', 'amount_minor', 'currency', 'status', 'refunded_minor', 'verified_at', 'created_at'])
            + ['sandbox' => in_array($payment->provider, ['mock', 'marzpay_sandbox', \App\Services\FlutterwaveClient::TEST], true), 'can_cancel' => $payment->provider === 'mock', 'receipt' => in_array($payment->status, ['paid', 'partially_refunded', 'refunded'], true) ? $payment->public_id : null,
                'purchase' => $payment->snapshot,
                'currency_decimals' => DB::table('marketplace_countries')->where('currency', $payment->currency)->value('currency_decimals'),
                'refunds' => DB::table('marketplace_refunds')->where('payment_id', $payment->id)
                    ->get(['public_id', 'amount_minor', 'reason', 'created_at'])];
    }

    public function refund(RefundPaymentRequest $request, MarketplacePaymentIntent $payment, \App\Services\MarketplaceRefundService $service)
    {
        $data = $request->validated();
        $refund = $service->refund($request->user(), $payment, $data);

        return response()->json(['data' => ['public_id' => $refund->public_id, 'amount_minor' => (int) $refund->amount_minor, 'sandbox' => true]]);
    }
}
