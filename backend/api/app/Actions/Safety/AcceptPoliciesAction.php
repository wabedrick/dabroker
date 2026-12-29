<?php

namespace App\Actions\Safety;

use App\Models\PolicyAcceptance;
use App\Models\User;

/** Records that an account agreed to the current policies. The first date stands. */
class AcceptPoliciesAction
{
    public function __invoke(User $user, string $version): PolicyAcceptance
    {
        abort_unless(hash_equals((string) config('policies.version'), $version), 409, 'The terms have changed. Read the new version, then agree again.');

        return PolicyAcceptance::firstOrCreate(['user_id' => $user->id, 'version' => $version], ['accepted_at' => now()]);
    }
}
