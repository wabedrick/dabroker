<?php

namespace App\Http\Controllers;

use App\Actions\Account\DeleteAccountAction;
use App\Models\User;
use App\Services\OtpService;
use App\Services\SecurityMonitor;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Illuminate\View\View;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

/**
 * Deleting an account from the web, for people who no longer have the app. An
 * emailed code proves the address is theirs. Every answer before a correct
 * code is the same whether or not an account exists.
 */
class DeleteAccountPageController extends Controller
{
    private const PURPOSE = 'account_deletion';

    private const SESSION_KEY = 'account_deletion_email';

    public function show(Request $request): View
    {
        return view('legal.delete-account', ['email' => $request->session()->get(self::SESSION_KEY)]);
    }

    public function sendCode(Request $request, OtpService $otp): RedirectResponse
    {
        if ($request->boolean('restart')) {
            $request->session()->forget(self::SESSION_KEY);

            return redirect('/delete-account#request');
        }
        $email = $request->validate(['email' => ['required', 'email:rfc', 'max:255']])['email'];
        $request->session()->put(self::SESSION_KEY, $email);

        // After the response, so how long it takes says nothing about the address.
        defer(function () use ($email, $otp): void {
            $account = $this->account($email);
            if (! $account) {
                return;
            }
            try {
                $otp->send($account->email, self::PURPOSE);
            } catch (ThrottleRequestsException) {
                Log::notice('Account deletion code not sent: too many requests for one address');
            } catch (\Throwable $error) {
                Log::error('Account deletion code could not be sent', ['error_type' => $error::class]);
            }
        });

        return redirect('/delete-account#request');
    }

    public function confirm(Request $request, OtpService $otp, DeleteAccountAction $deleteAccountAction, SecurityMonitor $securityMonitor): RedirectResponse|View
    {
        $data = $request->validate(
            ['code' => ['required', 'digits:6'], 'understood' => ['accepted']],
            ['understood.accepted' => 'Tick the box to confirm that you want to delete the account.'],
        );
        $email = $request->session()->get(self::SESSION_KEY);
        if (! is_string($email)) {
            return redirect('/delete-account#request');
        }
        $account = $this->account($email);
        if (! $account || ! $this->codeMatches($otp, $account, $data['code'])) {
            $securityMonitor->record('account.deletion_refused');

            return redirect('/delete-account#request')->withErrors(['code' => 'This code is wrong or has expired. Check it, or ask for a new one.']);
        }

        try {
            $deletion = $deleteAccountAction($account, 'website');
        } catch (ConflictHttpException $conflict) {
            $request->session()->forget(self::SESSION_KEY);

            return redirect('/delete-account#request')->withErrors(['account' => $conflict->getMessage()]);
        } catch (\Throwable $error) {
            report($error);

            return redirect('/delete-account#request')->withErrors(['account' => 'We could not delete the account just now. Nothing was removed. Ask for a new code and try again.']);
        }
        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return view('legal.account-deleted', ['reference' => $deletion->public_id]);
    }

    /** Suspended and removed accounts count too: their holders may still have data erased. */
    private function account(string $email): ?User
    {
        return User::withTrashed()->where('email', $email)->first();
    }

    private function codeMatches(OtpService $otp, User $account, string $code): bool
    {
        try {
            return $otp->verify($account->email, self::PURPOSE, $code);
        } catch (ThrottleRequestsException) {
            return false;
        }
    }
}
