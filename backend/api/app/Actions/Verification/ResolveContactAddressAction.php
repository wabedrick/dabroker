<?php

namespace App\Actions\Verification;

use App\Models\User;

/** The contact address a verification code goes to, once delivery is possible. */
class ResolveContactAddressAction
{
    /** @param  'email'  $channel */
    public function __invoke(User $user, string $channel): string
    {
        $address = (string) $user->{$channel};
        abort_unless(filter_var($address, FILTER_VALIDATE_EMAIL), 422, 'Add a valid contact to your profile first.');
        if (! app()->environment('local', 'testing')) {
            abort_unless($this->deliversMail(config('mail.default')), 503, 'Contact verification is temporarily unavailable.');
        }

        return $address;
    }

    /** Whether the mailer really sends mail (not log or array), following failover chains. */
    private function deliversMail(?string $name, array $parents = []): bool
    {
        if (! $name || in_array($name, $parents, true)) {
            return false;
        }
        $mailer = config('mail.mailers.'.$name, []);

        return match ($mailer['transport'] ?? null) {
            null, 'log', 'array' => false,
            'failover', 'roundrobin' => ! empty($mailer['mailers']) && collect($mailer['mailers'])
                ->every(fn ($child) => $this->deliversMail($child, [...$parents, $name])),
            default => true,
        };
    }
}
