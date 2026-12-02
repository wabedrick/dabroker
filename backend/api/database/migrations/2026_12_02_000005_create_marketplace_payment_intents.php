<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('marketplace_payment_intents', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('user_id')->constrained()->restrictOnDelete();
            $table->foreignId('booking_id')->unique()->constrained()->restrictOnDelete();
            $table->uuid('idempotency_key');
            $table->string('provider', 40);
            $table->string('provider_reference', 180)->nullable();
            $table->unsignedBigInteger('amount_minor');
            $table->char('currency', 3);
            $table->string('status', 20)->default('pending');
            $table->timestamp('verified_at')->nullable();
            $table->timestamps();
            $table->unique(['user_id', 'idempotency_key'], 'marketplace_payment_idempotency');
            $table->unique(['provider', 'provider_reference'], 'marketplace_payment_provider_reference');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marketplace_payment_intents');
    }
};
