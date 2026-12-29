<?php

namespace App\Actions\Safety;

use App\Models\User;
use App\Models\UserBlock;

/** Stops two people from contacting, booking with or reviewing each other. */
class BlockUserAction
{
    public function __invoke(User $blocker, User $blocked): UserBlock
    {
        abort_if($blocker->is($blocked), 422, 'You cannot block yourself.');

        return UserBlock::firstOrCreate(['blocker_id' => $blocker->id, 'blocked_id' => $blocked->id]);
    }
}
