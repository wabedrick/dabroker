<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('marketplace_subscriptions', function (Blueprint $table): void {
            $table->foreignId('organization_id')->nullable()->constrained('property_organizations')->restrictOnDelete();
            $table->string('billing_interval', 10)->default('monthly');
            $table->timestamp('reminder_sent_at')->nullable();
        });
        Schema::table('marketplace_payment_intents', function (Blueprint $table): void {
            $table->unsignedBigInteger('booking_id')->nullable()->change();
            $table->foreignId('subscription_id')->nullable()->unique()->constrained('marketplace_subscriptions')->restrictOnDelete();
            $table->string('purpose', 30)->default('booking');
            $table->json('snapshot')->nullable();
            $table->unsignedBigInteger('refunded_minor')->default(0);
        });
        Schema::create('marketplace_payment_events', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('payment_id')->constrained('marketplace_payment_intents')->restrictOnDelete();
            $table->string('provider', 40);
            $table->string('event_id', 180);
            $table->string('payload_hash', 64);
            $table->timestamps();
            $table->unique(['provider', 'event_id']);
        });
        Schema::create('marketplace_refunds', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('payment_id')->constrained('marketplace_payment_intents')->restrictOnDelete();
            $table->uuid('idempotency_key')->unique();
            $table->unsignedBigInteger('amount_minor');
            $table->string('provider_reference')->unique();
            $table->string('reason', 500);
            $table->foreignId('performed_by')->constrained('users')->restrictOnDelete();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marketplace_refunds');
        Schema::dropIfExists('marketplace_payment_events');
        Schema::table('marketplace_payment_intents', function (Blueprint $table): void {
            $table->dropConstrainedForeignId('subscription_id');
            $table->dropColumn(['purpose', 'snapshot', 'refunded_minor']);
        });
        // Keep booking_id nullable: digital history cannot be converted to bookings.
        Schema::table('marketplace_subscriptions', function (Blueprint $table): void {
            $table->dropConstrainedForeignId('organization_id');
            $table->dropColumn(['billing_interval', 'reminder_sent_at']);
        });
    }
};
