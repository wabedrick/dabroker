<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('listing_promotions', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('user_id')->constrained()->restrictOnDelete();
            $table->foreignId('property_id')->constrained()->restrictOnDelete();
            $table->foreignId('subscription_id')->constrained('marketplace_subscriptions')->restrictOnDelete();
            $table->uuid('idempotency_key');
            $table->char('country_code', 2);
            $table->string('package_code');
            $table->string('placement');
            $table->json('terms');
            $table->date('allowance_month');
            $table->timestamp('starts_at');
            $table->timestamp('ends_at');
            $table->unsignedBigInteger('impressions')->default(0);
            $table->unsignedBigInteger('views')->default(0);
            $table->unsignedBigInteger('enquiries')->default(0);
            $table->timestamps();
            $table->unique(['user_id', 'idempotency_key']);
            $table->index(['subscription_id', 'allowance_month']);
            $table->index(['user_id', 'country_code', 'allowance_month']);
            $table->index(['property_id', 'starts_at', 'ends_at']);
        });
    }

    public function down(): void { Schema::dropIfExists('listing_promotions'); }
};
