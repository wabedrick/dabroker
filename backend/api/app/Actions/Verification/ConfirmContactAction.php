<?php

namespace App\Actions\Verification;

use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\OtpService;
use Illuminate\Support\Facades\DB;

/** Checks a contact code and records the address as verified. */
class ConfirmContactAction
{
    public function __construct(
        private readonly OtpService $otp,
        private readonly MarketplaceVerificationService $verification,
        private readonly ResolveContactAddressAction $resolveContactAddressAction,
    ) {}

    /** @param  'email'  $channel */
    public function __invoke(User $user, string $channel, string $code): void
    {
        DB::transaction(function () use ($user, $channel, $code): void {
            $user = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            $address = ($this->resolveContactAddressAction)($user, $channel);
            abort_unless($this->otp->verify($address, 'marketplace_contact_'.$channel.'_'.$user->id, $code), 422, 'Invalid or expired code.');
            $user->forceFill([
                'marketplace_'.$channel.'_proof' => $this->verification->contactProof($address),
                $channel.'_verified_at' => now(),
            ])->save();
        });
    }
}
