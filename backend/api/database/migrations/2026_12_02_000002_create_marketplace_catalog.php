<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('marketplace_countries', function (Blueprint $table): void {
            $table->char('code', 2)->primary();
            $table->string('name');
            $table->char('currency', 3);
            $table->string('currency_symbol', 12);
            $table->unsignedTinyInteger('currency_decimals');
            $table->boolean('active')->default(false);
            $table->json('settings')->nullable();
            $table->timestamps();
        });

        Schema::create('marketplace_offers', function (Blueprint $table): void {
            $table->id();
            $table->char('country_code', 2);
            $table->foreign('country_code')->references('code')->on('marketplace_countries')->restrictOnDelete();
            $table->string('code', 50);
            $table->string('kind', 24);
            $table->string('name', 120);
            $table->text('description')->nullable();
            $table->unsignedBigInteger('price_minor');
            $table->unsignedBigInteger('annual_price_minor')->nullable();
            $table->json('terms');
            $table->boolean('active')->default(false);
            $table->timestamps();
            $table->unique(['country_code', 'code']);
            $table->index(['country_code', 'kind', 'active']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marketplace_offers');
        Schema::dropIfExists('marketplace_countries');
    }
};
