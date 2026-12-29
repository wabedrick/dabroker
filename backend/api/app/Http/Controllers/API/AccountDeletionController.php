<?php

namespace App\Http\Controllers\API;

use App\Actions\Account\DeleteAccountAction;
use App\Actions\Account\GetAccountDeletionBlockersAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Account\DeleteAccountRequest;
use App\Services\SecurityMonitor;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

/** Lets the signed-in person erase their own account, and nobody else's. */
class AccountDeletionController extends Controller
{
    /** What stands in the way, so the app can say so before asking for a password. */
    public function show(Request $request, GetAccountDeletionBlockersAction $getAccountDeletionBlockersAction): JsonResponse
    {
        $blockers = $getAccountDeletionBlockersAction($request->user());

        return response()->json(['data' => [
            'can_delete' => $blockers === [],
            'blockers' => $blockers,
            'retention_years' => (int) config('policies.financial_retention_years'),
        ]]);
    }

    public function destroy(DeleteAccountRequest $request, DeleteAccountAction $deleteAccountAction, SecurityMonitor $securityMonitor): JsonResponse
    {
        $user = $request->user();
        if (! Hash::check($request->validated('password'), $user->password)) {
            $securityMonitor->record('account.deletion_refused', ['account_id' => $user->id]);
            throw ValidationException::withMessages(['password' => 'This password is not correct.']);
        }

        $deletion = $deleteAccountAction($user, $request->hasSession() ? 'website' : 'app');
        if ($request->hasSession()) {
            Auth::guard('web')->logout();
            $request->session()->invalidate();
            $request->session()->regenerateToken();
        }

        return response()->json(['message' => 'Your account was deleted.', 'data' => ['reference' => $deletion->public_id]]);
    }
}
