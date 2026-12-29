<?php

namespace App\Actions\Safety;

use App\Models\PolicyAcceptance;
use App\Models\User;

/** The current policies, where to read them, and whether this account agreed to them. */
class GetPolicyStatusAction
{
    /** @return array{version: string, accepted: bool, accepted_at: ?string, support_email: ?string, links: array<string, string>} */
    public function __invoke(?User $user): array
    {
        $version = (string) config('policies.version');
        $accepted = $user ? PolicyAcceptance::where('user_id', $user->id)->where('version', $version)->first() : null;

        return [
            'version' => $version,
            'accepted' => $accepted !== null,
            'accepted_at' => $accepted?->accepted_at?->toIso8601String(),
            'support_email' => config('policies.support_email'),
            'links' => [
                'terms' => url('/terms-and-conditions'),
                'guidelines' => url('/community-guidelines'),
                'privacy' => url('/privacy-policy'),
                'refunds' => url('/refund-policy'),
                'support' => url('/support'),
                'delete_account' => url('/delete-account'),
            ],
        ];
    }
}
