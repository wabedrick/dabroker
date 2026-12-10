<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('marzpay_sandbox_checkouts', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('payment_id')->unique()->constrained('marketplace_payment_intents')->restrictOnDelete();
            $table->uuid('merchant_reference')->unique();
            $table->uuid('transaction_uuid')->nullable()->unique();
            $table->char('phone_hash', 64);
            $table->string('request_state', 20)->default('prepared');
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marzpay_sandbox_checkouts');
    }
};
