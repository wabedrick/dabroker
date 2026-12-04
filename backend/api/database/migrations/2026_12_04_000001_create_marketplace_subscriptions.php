<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('marketplace_subscriptions', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('user_id')->constrained()->restrictOnDelete();
            $table->char('country_code', 2);
            $table->foreign('country_code')->references('code')->on('marketplace_countries')->restrictOnDelete();
            $table->string('plan_code', 50);
            $table->string('plan_name', 120);
            $table->char('currency', 3);
            $table->unsignedBigInteger('price_minor');
            $table->json('terms');
            $table->string('status', 20);
            $table->timestamp('starts_at');
            $table->timestamp('ends_at');
            $table->timestamp('grace_ends_at');
            $table->timestamp('trial_started_at')->nullable();
            $table->timestamp('cancelled_at')->nullable();
            $table->timestamps();
            $table->index(['user_id', 'country_code', 'status']);
            $table->index(['status', 'grace_ends_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marketplace_subscriptions');
    }
};
