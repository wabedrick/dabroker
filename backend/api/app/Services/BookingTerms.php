<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\Lodging;
use Carbon\CarbonImmutable;

/** The payment rules of one booking, as they were when it was confirmed. */
final readonly class BookingTerms
{
    /** @param  array<string, int|string>  $values */
    private function __construct(private Booking $booking, private array $values) {}

    public static function of(Booking $booking): self
    {
        return new self($booking, [...self::current($booking->relationLoaded('lodging') ? $booking->lodging : null), ...($booking->payment_terms ?? [])]);
    }

    /**
     * The rules a booking of this lodging would get if it were confirmed now.
     *
     * @return array<string, int|string>
     */
    public static function current(?Lodging $lodging): array
    {
        $terms = config('bookings.terms');

        return $lodging ? [...$terms, 'check_in_time' => $lodging->checkInTime()] : $terms;
    }

    /** Local time as "HH:MM". */
    public function checkInTime(): string
    {
        return (string) $this->values['check_in_time'];
    }

    /** Bookings store dates only, so the arrival time comes from the terms, in local time. */
    public function checkInAt(): CarbonImmutable
    {
        return CarbonImmutable::parse($this->booking->check_in->toDateString().' '.$this->checkInTime(), config('bookings.timezone'))->utc();
    }

    public function arrivalOpensAt(): CarbonImmutable
    {
        return CarbonImmutable::parse($this->booking->check_in->toDateString(), config('bookings.timezone'))->utc();
    }

    /** Late confirmations still leave the guest two hours to pay. */
    public function paymentDueAt(CarbonImmutable $confirmedAt): CarbonImmutable
    {
        return $confirmedAt->addHours((int) $this->values['pay_within_hours'])->min($this->checkInAt())->max($confirmedAt->addHours(2));
    }

    public function payoutDueAt(CarbonImmutable $from): CarbonImmutable
    {
        return $from->addHours((int) $this->values['payout_after_hours']);
    }

    public function guestRefundPercent(): int
    {
        return match (true) {
            now()->lte($this->fullRefundUntil()) => 100,
            now()->lte($this->partialRefundUntil()) => (int) $this->values['partial_refund_percent'],
            default => 0,
        };
    }

    /** @return list<string> The rules as the guest reads them before paying. */
    public function rules(): array
    {
        $full = $this->fullRefundUntil();
        $partial = $this->partialRefundUntil();
        $rules = [];
        if ($full->isFuture()) {
            $rules[] = "Cancel by {$this->local($full)} for a full refund, less the payment fee.";
        }
        if ($partial->isFuture()) {
            $rules[] = "Cancel by {$this->local($partial)} for a {$this->values['partial_refund_percent']}% refund, less the payment fee.";
        }
        $rules[] = $rules === [] ? 'There is no refund if you cancel or do not arrive.' : 'After that, or if you do not arrive, there is no refund.';
        $rules[] = 'If the host cancels, you are refunded in full.';
        $rules[] = "The host is paid {$this->values['payout_after_hours']} hours after check-in. If something is wrong when you arrive, report it before then.";

        return $rules;
    }

    public function local(\DateTimeInterface $time): string
    {
        return CarbonImmutable::instance($time)->setTimezone(config('bookings.timezone'))->format('j M Y, H:i');
    }

    private function fullRefundUntil(): CarbonImmutable
    {
        return $this->checkInAt()->subHours((int) $this->values['full_refund_hours']);
    }

    private function partialRefundUntil(): CarbonImmutable
    {
        return $this->checkInAt()->subHours((int) $this->values['partial_refund_hours']);
    }
}
