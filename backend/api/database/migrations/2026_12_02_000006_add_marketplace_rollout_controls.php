<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('marketplace_feature_flags', function (Blueprint $table): void {
            $table->id();
            $table->string('scope', 6);
            $table->string('feature', 46);
            $table->boolean('enabled');
            $table->timestamps();
            $table->unique(['scope', 'feature']);
        });

        Schema::create('marketplace_listing_allowances', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->char('country_code', 2);
            $table->foreign('country_code')->references('code')->on('marketplace_countries')->restrictOnDelete();
            $table->foreignId('user_id')->nullable()->constrained()->restrictOnDelete();
            $table->foreignId('organization_id')->nullable()->constrained('property_organizations')->restrictOnDelete();
            $table->unsignedInteger('listing_limit');
            $table->timestamp('starts_at');
            $table->timestamp('ends_at');
            $table->timestamp('revoked_at')->nullable();
            $table->timestamps();
            $table->index(['country_code', 'user_id', 'revoked_at'], 'listing_allowance_user');
            $table->index(['country_code', 'organization_id', 'revoked_at'], 'listing_allowance_org');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marketplace_listing_allowances');
        Schema::dropIfExists('marketplace_feature_flags');
    }
};
