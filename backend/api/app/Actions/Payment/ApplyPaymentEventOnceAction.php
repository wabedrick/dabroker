<?php

namespace App\Actions\Payment;

use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use Closure;
use Illuminate\Support\Facades\DB;

/**
 * Applies a provider event at most once, while holding the buyer's lock.
 *
 * A replay with the same payload is ignored. A replay whose payload or
 * payment differs is refused with a 409.
 */
final class ApplyPaymentEventOnceAction
{
    public function __invoke(MarketplacePaymentIntent $payment, string $provider, string $eventId, string $digest,
        string $conflictMessage, Closure $apply): void
    {
        DB::transaction(function () use ($payment, $provider, $eventId, $digest, $conflictMessage, $apply): void {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $existing = DB::table('marketplace_payment_events')
                ->where('provider', $provider)->where('event_id', $eventId)->first();
            if ($existing) {
                abort_unless($existing->payload_hash === $digest && (int) $existing->payment_id === (int) $payment->id, 409, $conflictMessage);

                return;
            }
            $apply();
            DB::table('marketplace_payment_events')->insert([
                'payment_id' => $payment->id, 'provider' => $provider, 'event_id' => $eventId,
                'payload_hash' => $digest, 'created_at' => now(), 'updated_at' => now(),
            ]);
        }, 3);
    }
}
