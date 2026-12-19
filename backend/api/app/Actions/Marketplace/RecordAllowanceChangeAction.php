<?php

namespace App\Actions\Marketplace;

use App\Models\MarketplaceListingAllowance;
use App\Models\ModerationLog;
use App\Models\User;

final class RecordAllowanceChangeAction
{
    public function __invoke(User $administrator, MarketplaceListingAllowance $grant, string $action, array $before, array $after): void
    {
        ModerationLog::create([
            'moderatable_type' => MarketplaceListingAllowance::class, 'moderatable_id' => $grant->id,
            'moderatable_public_id' => $grant->public_id, 'performed_by' => $administrator->id,
            'action' => $action, 'old_values' => $before, 'new_values' => $after,
        ]);
    }
}
