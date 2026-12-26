<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\BookingSettlement;
use App\Models\HostPayoutAccount;
use App\Models\MarketplacePaymentIntent;
use App\Models\ModerationLog;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Decides who receives the money of a paid booking, and records when it was sent.
 *
 * It never moves money. Staff send refunds and payouts in Flutterwave, then
 * record the reference here.
 */
class BookingSettlementService
{
    /** Starts the settlement of a newly paid booking. Call inside a transaction that locked the booking. */
    public function open(Booking $booking, MarketplacePaymentIntent $payment): BookingSettlement
    {
        $settlement = BookingSettlement::where('booking_id', $booking->id)->lockForUpdate()->first();
        if ($settlement) {
            return $settlement;
        }
        $terms = BookingTerms::of($booking);
        $settlement = BookingSettlement::create([
            'booking_id' => $booking->id, 'payment_id' => $payment->id, 'currency' => $payment->currency,
            'paid_minor' => $payment->amount_minor, 'payout_minor' => $payment->amount_minor,
            'payout_due_at' => $terms->payoutDueAt($terms->checkInAt()->max($payment->verified_at ?? now())),
        ]);
        $this->divide($settlement, $booking, 0);
        if ($booking->status === 'cancelled') {
            // The stay was already off when the money arrived, so the guest gets all of it back.
            $this->divide($settlement, $booking, 100);
            $this->announceRefund($settlement, $booking);
        }

        return $settlement;
    }

    /** Stops a cancellation that would undo money already sent or a decision by staff. */
    public function assertCancellable(Booking $booking, string $by): void
    {
        $settlement = $this->locked($booking);
        if (! $settlement) {
            return;
        }
        abort_if($settlement->payout_status === 'sent' || $settlement->refund_status === 'sent' || $settlement->resolved_at !== null, 409,
            'The payment for this stay has already been settled. Contact support to change it.');
        abort_if($settlement->payout_status === 'held' && $by === 'guest', 409,
            'Our team is reviewing the problem you reported. They will decide your refund.');
    }

    /** Applies the refund rules to a booking that was just cancelled. */
    public function cancel(Booking $booking): void
    {
        if (! $settlement = $this->locked($booking)) {
            return;
        }
        $byGuest = $booking->cancelled_by === 'guest';
        $this->divide($settlement, $booking, $byGuest ? BookingTerms::of($booking)->guestRefundPercent() : 100, $byGuest);
        $this->announceRefund($settlement, $booking);
    }

    /** What the guest would receive by cancelling now. */
    public function guestRefundNow(BookingSettlement $settlement, Booking $booking): int
    {
        return $this->shares($settlement, $booking, BookingTerms::of($booking)->guestRefundPercent(), true)['refund_minor'];
    }

    public function confirmArrival(Booking $booking, User $guest): void
    {
        $this->asGuest($booking, $guest, function (Booking $current, BookingSettlement $settlement): void {
            if ($current->arrived_at) {
                return;
            }
            $current->update(['arrived_at' => now()]);
            $settlement->update(['payout_due_at' => BookingTerms::of($current)->payoutDueAt(now()->toImmutable())]);
            AccountNotification::send(User::find($current->lodging->host_id), new AccountNotification(
                'booking.arrived', 'Guest arrived', "Your guest confirmed arriving at {$current->lodging->title}.",
                AccountNotification::target('booking', $current->public_id)));
        });
    }

    public function reportProblem(Booking $booking, User $guest, string $problem): void
    {
        $this->asGuest($booking, $guest, function (Booking $current, BookingSettlement $settlement) use ($problem): void {
            abort_if($settlement->problem_reported_at !== null, 409, 'You have already reported a problem with this stay.');
            $settlement->update(['problem' => $problem, 'problem_reported_at' => now(), 'payout_status' => 'held']);
            $target = AccountNotification::target('booking', $current->public_id);
            AccountNotification::staff(new AccountNotification('payment.review', 'Problem with a stay',
                "A guest reported a problem with booking {$current->public_id}. The host's payout is on hold until you decide."));
            AccountNotification::send(User::find($current->lodging->host_id), new AccountNotification('booking.problem', 'Guest reported a problem',
                "Your guest reported a problem at {$current->lodging->title}. Your payout is on hold while our team reviews it.", $target));
        });
    }

    /** Staff decide a reported problem by choosing how much of the price the guest gets back. */
    public function resolve(BookingSettlement $settlement, User $staff, int $refundPercent, string $note): BookingSettlement
    {
        return $this->asStaff($settlement, $staff, function (BookingSettlement $current, Booking $booking) use ($staff, $refundPercent, $note): void {
            abort_unless($current->payout_status === 'held', 409, 'There is no open problem to decide.');
            $current->fill(['resolution' => $note, 'resolved_at' => now(), 'resolved_by' => $staff->id]);
            $this->divide($current, $booking, $refundPercent);
            $target = AccountNotification::target('booking', $booking->public_id);
            $refund = $this->money($current, $current->refund_minor);
            $payout = $this->money($current, $current->payout_minor);
            AccountNotification::send(User::find($booking->user_id), new AccountNotification('payment.refund_review', 'Problem reviewed',
                ($current->refund_minor > 0 ? "You will be refunded {$refund}." : 'No refund is due.')." {$note}", $target));
            AccountNotification::send(User::find($booking->lodging->host_id), new AccountNotification('booking.problem', 'Problem reviewed',
                ($current->payout_minor > 0 ? "You will be paid {$payout} for this stay." : 'No payout is due for this stay.')." {$note}", $target));
            $this->log($current, $staff, 'booking_problem_resolved', ['refund_percent' => $refundPercent, 'note' => $note]);
        });
    }

    /** Records a payout that staff already sent to the host. */
    public function recordPayout(BookingSettlement $settlement, User $staff, int $amountMinor, string $reference): BookingSettlement
    {
        return $this->asStaff($settlement, $staff, function (BookingSettlement $current, Booking $booking) use ($staff, $amountMinor, $reference): void {
            if ($current->payout_status === 'sent' && $current->payout_reference === $reference) {
                return;
            }
            abort_unless($current->payout_status === 'pending', 409, 'This payout is not waiting to be sent.');
            abort_if($current->payout_due_at->isFuture(), 409, 'This payout is not due yet.');
            abort_unless($amountMinor === $current->payout_minor, 409, 'The payout amount has changed. Reload the page and check it again.');
            abort_if(BookingSettlement::where('payout_reference', $reference)->exists(), 409, 'This reference is already used by another payout.');
            $account = HostPayoutAccount::where('user_id', $booking->lodging->host_id)->first();
            abort_unless($account !== null, 409, 'The host has not added payout details.');
            $current->update(['payout_status' => 'sent', 'payout_reference' => $reference, 'payout_sent_at' => now(), 'payout_sent_by' => $staff->id]);
            AccountNotification::send(User::find($booking->lodging->host_id), new AccountNotification('payment.payout_sent', 'Payout sent',
                "{$this->money($current, $current->payout_minor)} for the stay at {$booking->lodging->title} was sent to your {$account->provider} account {$account->maskedNumber()}.",
                AccountNotification::target('booking', $booking->public_id)));
            $this->log($current, $staff, 'booking_payout_recorded', ['amount_minor' => $amountMinor, 'reference' => $reference,
                'account' => "{$account->provider} {$account->maskedNumber()}"]);
        });
    }

    /** Records a refund that staff already made in Flutterwave. */
    public function recordRefund(BookingSettlement $settlement, User $staff, int $amountMinor, string $reference): BookingSettlement
    {
        return $this->asStaff($settlement, $staff, function (BookingSettlement $current, Booking $booking) use ($staff, $amountMinor, $reference): void {
            if ($current->refund_status === 'sent' && $current->refund_reference === $reference) {
                return;
            }
            abort_unless($current->refund_status === 'due', 409, 'This refund is not waiting to be sent.');
            abort_unless($amountMinor === $current->refund_minor, 409, 'The refund amount has changed. Reload the page and check it again.');
            $payment = MarketplacePaymentIntent::whereKey($current->payment_id)->lockForUpdate()->firstOrFail();
            $unique = $payment->provider.':'.$reference;
            abort_if(DB::table('marketplace_refunds')->where('provider_reference', $unique)->exists(), 409, 'This reference is already used by another refund.');
            DB::table('marketplace_refunds')->insert(['public_id' => (string) Str::uuid(), 'payment_id' => $payment->id,
                'idempotency_key' => $current->public_id, 'amount_minor' => $amountMinor, 'provider_reference' => $unique,
                'reason' => $current->resolution ?? 'Booking cancelled', 'performed_by' => $staff->id, 'created_at' => now(), 'updated_at' => now()]);
            $payment->update(['refunded_minor' => $amountMinor, 'status' => $amountMinor === $payment->amount_minor ? 'refunded' : 'partially_refunded']);
            $current->update(['refund_status' => 'sent', 'refund_reference' => $reference, 'refund_sent_at' => now()]);
            AccountNotification::send(User::find($booking->user_id), new AccountNotification('payment.refunded', 'Refund sent',
                "Your refund of {$this->money($current, $amountMinor)} was sent. It can take several working days to arrive.",
                AccountNotification::target('booking', $booking->public_id)));
            $this->log($current, $staff, 'booking_refund_recorded', ['amount_minor' => $amountMinor, 'reference' => $reference]);
        });
    }

    /** Tells staff about payouts that became due, and hosts who still need to say where to be paid. */
    public function announceDuePayouts(): int
    {
        $count = 0;
        BookingSettlement::where('payout_status', 'pending')->where('payout_due_at', '<=', now())->whereNull('payout_announced_at')
            ->with(['booking' => fn ($booking) => $booking->with($this->lodging())])->eachById(function (BookingSettlement $settlement) use (&$count): void {
                if (! BookingSettlement::whereKey($settlement->id)->whereNull('payout_announced_at')->update(['payout_announced_at' => now()])) {
                    return;
                }
                $count++;
                AccountNotification::staff(new AccountNotification('payment.payout_due', 'Host payout ready',
                    "{$this->money($settlement, $settlement->payout_minor)} is due to the host for booking {$settlement->booking->public_id}."));
                $hostId = $settlement->booking->lodging?->host_id;
                if ($hostId && ! HostPayoutAccount::where('user_id', $hostId)->exists()) {
                    AccountNotification::send(User::find($hostId), new AccountNotification('payment.payout_details', 'Add your payout details',
                        'Your payout is ready, but we do not know where to send it. Open this booking to add your payout details.',
                        AccountNotification::target('booking', $settlement->booking->public_id)));
                }
            }, 50);

        return $count;
    }

    public function money(BookingSettlement $settlement, int $minor): string
    {
        $scale = (int) DB::table('marketplace_countries')->where('currency', $settlement->currency)->value('currency_decimals');

        return $settlement->currency.' '.number_format((float) bcdiv((string) $minor, bcpow('10', (string) $scale), $scale), $scale);
    }

    private function announceRefund(BookingSettlement $settlement, Booking $booking): void
    {
        $amount = $this->money($settlement, $settlement->refund_minor);
        if ($settlement->refund_minor > 0) {
            $payment = MarketplacePaymentIntent::findOrFail($settlement->payment_id);
            AccountNotification::staff(new AccountNotification('payment.review', 'Refund to send',
                "Refund {$amount} for cancelled booking {$booking->public_id}. Provider: {$payment->provider}, transaction {$payment->provider_reference}."));
        }
        $fee = $settlement->withheld_fee_minor > 0 ? " The payment fee of {$this->money($settlement, $settlement->withheld_fee_minor)} is not refunded." : '';
        AccountNotification::send(User::find($booking->user_id), new AccountNotification('payment.refund_review',
            $settlement->refund_minor > 0 ? 'Refund on its way' : 'No refund due',
            $settlement->refund_minor > 0 ? "You will be refunded {$amount} for your cancelled booking.{$fee}"
                : 'Your booking was cancelled too late for a refund under its cancellation rules.',
            AccountNotification::target('booking', $booking->public_id)));
    }

    private function divide(BookingSettlement $settlement, Booking $booking, int $refundPercent, bool $withholdFee = false): void
    {
        $shares = $this->shares($settlement, $booking, $refundPercent, $withholdFee);
        $settlement->fill($shares)->fill([
            'refund_status' => $shares['refund_minor'] > 0 ? 'due' : 'none',
            'payout_status' => $shares['payout_minor'] > 0 ? 'pending' : 'none',
        ])->save();
    }

    /** @return array{refund_minor: int, withheld_fee_minor: int, payout_minor: int, commission_minor: int} */
    private function shares(BookingSettlement $settlement, Booking $booking, int $refundPercent, bool $withholdFee): array
    {
        $paid = $settlement->paid_minor;
        $guestShare = intdiv($paid * $refundPercent, 100);
        $hostShare = $paid - $guestShare;
        $fee = $withholdFee ? min($settlement->provider_fee_minor, $guestShare) : 0;
        // Commission applies only to what the host keeps, at the rate recorded with the booking.
        $total = (string) $booking->total_price;
        $commission = bccomp($total, '0', 2) === 1
            ? min($hostShare, (int) bcdiv(bcmul((string) ($booking->commission_amount ?? '0'), (string) $hostShare, 2), $total, 0)) : 0;

        return ['refund_minor' => $guestShare - $fee, 'withheld_fee_minor' => $fee,
            'payout_minor' => $hostShare - $commission, 'commission_minor' => $commission];
    }

    /** Finds the settlement of a locked booking, creating it for one that was paid without it. */
    private function locked(Booking $booking): ?BookingSettlement
    {
        if ($settlement = BookingSettlement::where('booking_id', $booking->id)->lockForUpdate()->first()) {
            return $settlement;
        }
        $payment = MarketplacePaymentIntent::where('booking_id', $booking->id)->where('purpose', 'booking')->where('status', 'paid')->lockForUpdate()->first();

        return $payment ? $this->open($booking, $payment) : null;
    }

    /** A host may have deleted the lodging since, but is still owed the money. */
    private function lodging(): array
    {
        return ['lodging' => fn ($lodging) => $lodging->withTrashed()];
    }

    /** @param  callable(Booking, BookingSettlement): void  $action */
    private function asGuest(Booking $booking, User $guest, callable $action): void
    {
        abort_unless((int) $booking->user_id === (int) $guest->id, 403);
        DB::transaction(function () use ($booking, $action): void {
            $current = Booking::with($this->lodging())->lockForUpdate()->findOrFail($booking->id);
            $settlement = $this->locked($current);
            abort_unless($this->arrivalWindowOpen($current, $settlement), 409, 'This is only possible from the day of check-in until the host is due to be paid.');
            $action($current, $settlement);
        }, 3);
    }

    public function arrivalWindowOpen(Booking $booking, ?BookingSettlement $settlement): bool
    {
        return $settlement !== null && in_array($booking->status, ['confirmed', 'completed'], true)
            && in_array($settlement->payout_status, ['pending', 'held'], true) && $settlement->resolved_at === null
            && BookingTerms::of($booking)->arrivalOpensAt()->isPast() && $settlement->payout_due_at->isFuture();
    }

    /** @param  callable(BookingSettlement, Booking): void  $action */
    private function asStaff(BookingSettlement $settlement, User $staff, callable $action): BookingSettlement
    {
        return DB::transaction(function () use ($settlement, $staff, $action): BookingSettlement {
            $booking = Booking::with($this->lodging())->lockForUpdate()->findOrFail($settlement->booking_id);
            abort_if(in_array((int) $staff->id, [(int) $booking->user_id, (int) $booking->lodging->host_id], true), 403,
                'Another staff member must handle a stay you took part in.');
            $current = BookingSettlement::whereKey($settlement->id)->lockForUpdate()->firstOrFail();
            $action($current, $booking);

            return $current;
        }, 3);
    }

    private function log(BookingSettlement $settlement, User $staff, string $action, array $meta): void
    {
        ModerationLog::create(['moderatable_type' => BookingSettlement::class, 'moderatable_id' => $settlement->id,
            'performed_by' => $staff->id, 'action' => $action, 'meta' => $meta]);
    }
}
