<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /** One row per checkout page. A booking keeps one payment, but may need several pages if earlier ones expire. */
    public function up(): void
    {
        Schema::create('flutterwave_checkouts', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('payment_id')->constrained('marketplace_payment_intents')->restrictOnDelete();
            $table->uuid('tx_ref')->unique();
            $table->string('link', 500)->nullable();
            $table->timestamp('expires_at')->nullable();
            $table->timestamp('paid_at')->nullable();
            $table->timestamps();
            $table->index(['paid_at', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('flutterwave_checkouts');
    }
};
