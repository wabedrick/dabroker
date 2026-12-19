<?php

namespace App\Actions\Verification;

use App\Models\MarketplaceVerification;
use App\Models\User;
use App\Notifications\AccountNotification;

/** Tells the applicant about a decision on their evidence. */
class NotifyVerificationDecisionAction
{
    public function __invoke(MarketplaceVerification $case): void
    {
        $label = $case->kindLabel();
        $reason = $case->decision_reason ? " Reason: {$case->decision_reason}" : '';
        [$type, $title, $body] = match ($case->status) {
            'under_review' => ['verification.under_review', 'Verification under review', "An administrator is reviewing your {$label} evidence."],
            'approved' => ['verification.approved', 'Verification approved', $case->kind === 'identity'
                ? 'Your owner verification is approved. Eligible pending properties are published automatically.'
                : "Your {$label} verification is approved."],
            'rejected' => ['verification.rejected', 'Verification not approved', "Your {$label} evidence was not approved.{$reason}"],
            'suspended' => ['verification.suspended', 'Verification suspended', "Your {$label} verification was suspended.{$reason}"],
            default => [null, null, null],
        };
        if ($type !== null) {
            AccountNotification::send(User::find($case->submitted_by), new AccountNotification(
                $type, $title, $body, AccountNotification::target('verification', $case->public_id),
            ));
        }
    }
}
