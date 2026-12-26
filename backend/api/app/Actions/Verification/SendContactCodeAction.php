<?php

namespace App\Actions\Verification;

use App\Models\User;
use App\Services\OtpService;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Support\Facades\Log;

/** Sends a one-time code that proves the account controls its contact address. */
class SendContactCodeAction
{
    public function __construct(
        private readonly OtpService $otp,
        private readonly ResolveContactAddressAction $resolveContactAddressAction,
    ) {}

    /** @param  'email'  $channel */
    public function __invoke(User $user, string $channel): void
    {
        $address = ($this->resolveContactAddressAction)($user, $channel);
        try {
            $this->otp->send($address, 'marketplace_contact_'.$channel.'_'.$user->id);
        } catch (ThrottleRequestsException $error) {
            throw $error;
        } catch (\Exception $error) {
            Log::warning('Marketplace verification delivery failed', [
                'channel' => $channel, 'error_type' => $error::class,
            ]);
            abort(503, 'Verification delivery is temporarily unavailable. Please retry.');
        }
    }
}
