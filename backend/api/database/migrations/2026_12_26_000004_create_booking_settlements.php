<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('bookings', function (Blueprint $table): void {
            $table->json('payment_terms')->nullable();
            // Null when payment is optional, as it was when the booking was confirmed.
            $table->timestamp('payment_due_at')->nullable()->index();
            $table->timestamp('arrived_at')->nullable();
            $table->string('cancelled_by', 10)->nullable();
        });
        Schema::create('host_payout_accounts', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained()->cascadeOnDelete();
            $table->string('method', 20);
            $table->string('provider', 80);
            $table->text('account_name');
            $table->text('account_number');
            $table->timestamps();
        });
        // Who receives the money of one paid booking. Amounts are in minor units and always
        // satisfy: paid = refund + withheld fee + payout + commission.
        Schema::create('booking_settlements', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('booking_id')->unique()->constrained()->restrictOnDelete();
            $table->foreignId('payment_id')->unique()->constrained('marketplace_payment_intents')->restrictOnDelete();
            $table->char('currency', 3);
            $table->unsignedBigInteger('paid_minor');
            $table->unsignedBigInteger('provider_fee_minor')->default(0);
            $table->unsignedBigInteger('refund_minor')->default(0);
            $table->unsignedBigInteger('withheld_fee_minor')->default(0);
            $table->unsignedBigInteger('payout_minor');
            $table->unsignedBigInteger('commission_minor')->default(0);
            $table->string('refund_status', 10)->default('none');
            $table->string('refund_reference', 180)->nullable();
            $table->timestamp('refund_sent_at')->nullable();
            $table->string('payout_status', 10)->default('pending');
            $table->dateTime('payout_due_at');
            $table->timestamp('payout_announced_at')->nullable();
            $table->string('payout_reference', 180)->nullable()->unique();
            $table->timestamp('payout_sent_at')->nullable();
            $table->foreignId('payout_sent_by')->nullable()->constrained('users')->restrictOnDelete();
            $table->text('problem')->nullable();
            $table->timestamp('problem_reported_at')->nullable();
            $table->string('resolution', 500)->nullable();
            $table->timestamp('resolved_at')->nullable();
            $table->foreignId('resolved_by')->nullable()->constrained('users')->restrictOnDelete();
            $table->timestamps();
            $table->index(['payout_status', 'payout_due_at']);
            $table->index('refund_status');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('booking_settlements');
        Schema::dropIfExists('host_payout_accounts');
        Schema::table('bookings', function (Blueprint $table): void {
            $table->dropIndex(['payment_due_at']);
            $table->dropColumn(['payment_terms', 'payment_due_at', 'arrived_at', 'cancelled_by']);
        });
    }
};
