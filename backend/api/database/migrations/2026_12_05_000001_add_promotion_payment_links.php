<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('marketplace_payment_intents', function (Blueprint $table): void {
            $table->foreignId('promotion_property_id')->nullable()->constrained('properties')->restrictOnDelete();
        });
        Schema::table('listing_promotions', function (Blueprint $table): void {
            $table->unsignedBigInteger('subscription_id')->nullable()->change();
            $table->foreignId('payment_id')->nullable()->unique()->constrained('marketplace_payment_intents')->restrictOnDelete();
        });
    }
    public function down(): void
    {
        Schema::table('listing_promotions', fn (Blueprint $table) => $table->dropConstrainedForeignId('payment_id'));
        Schema::table('marketplace_payment_intents', fn (Blueprint $table) => $table->dropConstrainedForeignId('promotion_property_id'));
    }
};
