<?php

namespace Tests\Concerns;

use App\Models\MarketplaceVerification;
use App\Models\User;
use App\Services\MarketplaceVerificationService;

trait VerifiesPropertyOwners
{
    /** Only identity-verified people may bid. */
    protected function verifiedBidder(): User
    {
        return tap(User::factory()->create(), $this->verifyPropertyOwner(...));
    }

    protected function verifyPropertyOwner(User $owner): void
    {
        MarketplaceVerification::create([
            'kind' => 'identity', 'submitted_by' => $owner->id, 'status' => 'approved',
            'reviewed_at' => now(),
            'subject_fingerprint' => app(MarketplaceVerificationService::class)->identityFingerprint($owner),
        ]);
    }
}
