<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('marketplace_evidence_requirements', fn (Blueprint $table) => $table->json('accepted_evidence')->nullable());
    }

    public function down(): void
    {
        Schema::table('marketplace_evidence_requirements', fn (Blueprint $table) => $table->dropColumn('accepted_evidence'));
    }
};
