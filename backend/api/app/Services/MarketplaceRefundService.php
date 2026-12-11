<?php

namespace App\Services;

use App\Models\MarketplacePaymentIntent;
use App\Models\MarketplaceSubscription;
use App\Models\ModerationLog;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class MarketplaceRefundService
{
    public function refund(User $reviewer, MarketplacePaymentIntent $payment, array $data): object
    {
        app(SubscriptionBillingService::class)->assertSandbox();
        abort_unless($reviewer->hasAnyRole(['admin', 'super_admin']) && $reviewer->can('marketplace.manage_billing'), 403);
        abort_if((int) $reviewer->id === (int) $payment->user_id, 403, 'Another billing reviewer must approve this refund.');

        return DB::transaction(function () use ($reviewer, $payment, $data) {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $current = MarketplacePaymentIntent::whereKey($payment->id)->lockForUpdate()->firstOrFail();
            abort_unless($current->provider === 'mock' && in_array($current->purpose, ['subscription', 'promotion'], true), 409, 'Only development digital purchase refunds are supported.');
            $existing = DB::table('marketplace_refunds')->where('idempotency_key', $data['idempotency_key'])->first();
            if ($existing) {
                abort_unless((int) $existing->payment_id === (int) $current->id &&
                    (int) $existing->amount_minor === (int) $data['amount_minor'] && $existing->reason === $data['reason'], 409, 'Conflicting refund retry.');

                return $existing;
            }
            abort_unless(in_array($current->status, ['paid', 'partially_refunded'], true), 409, 'Payment is not refundable.');
            $amount = (int) $data['amount_minor'];
            abort_unless($amount > 0 && $amount <= $current->amount_minor - $current->refunded_minor, 422, 'Refund exceeds the remaining paid amount.');
            $id = (string) Str::uuid();
            DB::table('marketplace_refunds')->insert([
                'public_id' => $id, 'payment_id' => $current->id, 'idempotency_key' => $data['idempotency_key'],
                'amount_minor' => $amount, 'provider_reference' => 'mock-refund-'.$id,
                'reason' => $data['reason'], 'performed_by' => $reviewer->id, 'created_at' => now(), 'updated_at' => now(),
            ]);
            $total = $current->refunded_minor + $amount;
            $full = $total === $current->amount_minor;
            $current->update(['refunded_minor' => $total, 'status' => $full ? 'refunded' : 'partially_refunded']);
            if ($full && $current->subscription_id) {
                MarketplaceSubscription::whereKey($current->subscription_id)->update(['status' => 'refunded']);
            }
            ModerationLog::create(['moderatable_type' => MarketplacePaymentIntent::class, 'moderatable_id' => $current->id,
                'performed_by' => $reviewer->id, 'action' => 'sandbox_payment_refunded',
                'meta' => ['refund' => $id, 'amount_minor' => $amount, 'currency' => $current->currency]]);

            return DB::table('marketplace_refunds')->where('public_id', $id)->first();
        }, 3);
    }
}
