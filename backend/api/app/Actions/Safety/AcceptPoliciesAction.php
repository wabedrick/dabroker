<?php

namespace App\Actions\Safety;

use App\Models\PolicyAcceptance;
use App\Models\User;
use App\Services\PolicyPages;

/** Records that an account agreed to the current policies. The first date stands. */
class AcceptPoliciesAction
{
    public function __construct(private readonly PolicyPages $policyPages) {}

    public function __invoke(User $user, string $version): PolicyAcceptance
    {
        abort_unless($this->policyPages->published(), 409, 'The terms are still being finalised. You do not need to agree yet.');
        abort_unless(hash_equals((string) config('policies.version'), $version), 409, 'The terms have changed. Read the new version, then agree again.');

        return PolicyAcceptance::firstOrCreate(['user_id' => $user->id, 'version' => $version], ['accepted_at' => now()]);
    }
}
