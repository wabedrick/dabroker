<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('marketplace_evidence_requirements', function (Blueprint $table): void {
            $table->id();
            $table->char('country_code', 2);
            $table->foreign('country_code')->references('code')->on('marketplace_countries')->restrictOnDelete();
            $table->string('kind', 12);
            $table->string('listing_type', 50);
            $table->unsignedTinyInteger('minimum_documents');
            $table->text('instructions');
            $table->timestamps();
            $table->unique(['country_code', 'kind', 'listing_type'], 'marketplace_evidence_rule_unique');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marketplace_evidence_requirements');
    }
};
