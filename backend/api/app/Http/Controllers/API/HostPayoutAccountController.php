<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Payment\SavePayoutAccountRequest;
use App\Models\HostPayoutAccount;
use App\Notifications\AccountNotification;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Where the signed-in host is paid. The full number is never sent back. */
class HostPayoutAccountController extends Controller
{
    public function show(Request $request): JsonResponse
    {
        return $this->respond(HostPayoutAccount::where('user_id', $request->user()->id)->first());
    }

    public function update(SavePayoutAccountRequest $request): JsonResponse
    {
        $user = $request->user();
        $account = HostPayoutAccount::updateOrCreate(['user_id' => $user->id], $request->validated());
        // Someone else using this account could redirect the money, so say so clearly.
        AccountNotification::send($user, new AccountNotification('payment.payout_details', 'Payout details changed',
            "Payouts will be sent to your {$account->provider} account {$account->maskedNumber()}. If you did not change this, contact support now."));

        return $this->respond($account);
    }

    private function respond(?HostPayoutAccount $account): JsonResponse
    {
        return response()->json(['data' => $account ? [
            'method' => $account->method, 'provider' => $account->provider, 'account_name' => $account->account_name,
            'account_number' => $account->maskedNumber(), 'updated_at' => $account->updated_at?->toIso8601String(),
        ] : null])->header('Cache-Control', 'private, no-store');
    }
}
