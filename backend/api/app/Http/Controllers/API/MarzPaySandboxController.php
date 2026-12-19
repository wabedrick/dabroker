<?php

namespace App\Http\Controllers\API;

use App\Actions\Payment\HandleMarzPayCallbackAction;
use App\Actions\Payment\PrepareMarzPayCheckoutAction;
use App\Actions\Payment\VerifyMarzPayCheckoutAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Payment\MarzPayWebhookRequest;
use App\Http\Requests\Payment\PrepareMarzPayCheckoutRequest;
use App\Http\Requests\Payment\VerifyMarzPayCheckoutRequest;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use Illuminate\Http\Request;

class MarzPaySandboxController extends Controller
{
    public function prepare(PrepareMarzPayCheckoutRequest $request, PrepareMarzPayCheckoutAction $prepare)
    {
        $data = $request->validated();
        [$payment, $checkout] = $prepare($request->user(), $data);

        return $this->summary($payment->fresh(), $checkout->fresh(), $payment->wasRecentlyCreated ? 201 : 200);
    }

    public function verify(VerifyMarzPayCheckoutRequest $request, MarketplacePaymentIntent $payment, VerifyMarzPayCheckoutAction $verify)
    {
        $data = $request->validated();
        [$verified, $checkout] = $verify($payment, $data['transaction_uuid'] ?? null);

        return $this->summary($verified, $checkout->fresh());
    }

    public function webhook(MarzPayWebhookRequest $request, HandleMarzPayCallbackAction $handle)
    {
        $data = $request->validated();
        $handle($data);

        return response()->json(['received' => true]);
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
