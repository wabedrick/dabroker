<?php

namespace App\Services;

use App\Models\TrustedDevice;
use App\Models\User;
use Illuminate\Support\Str;

/**
 * Lets an administrator skip the emailed code on a device where they entered one
 * recently. The password is still needed. Trust ends after a fixed time and is
 * cancelled whenever the account's password, email or status changes (see User).
 */
class TrustedDevices
{
    public function __construct(private readonly SecurityMonitor $securityMonitor) {}

    public function days(): int
    {
        return max(0, (int) config('otp.admin_trusted_device_days'));
    }

    /** Call only once the emailed code was accepted. Returns the secret the device keeps. */
    public function trust(User $user): string
    {
        $token = Str::random(64);
        $user->trustedDevices()->where('expires_at', '<=', now())->delete();
        $user->trustedDevices()->create(['token_hash' => hash('sha256', $token), 'expires_at' => now()->addDays($this->days())]);
        $this->securityMonitor->record('admin.device_trusted', ['account_id' => $user->id]);

        return $token;
    }

    public function recognises(User $user, ?string $token): bool
    {
        if (blank($token) || $this->days() === 0) {
            return false;
        }

        return TrustedDevice::where('user_id', $user->id)->where('token_hash', hash('sha256', $token))
            ->where('expires_at', '>', now())->update(['last_used_at' => now()]) === 1;
    }
}
