<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('marketplace_verifications', function (Blueprint $table): void {
            $table->date('inspected_on')->nullable();
            $table->uuid('inspection_document')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('marketplace_verifications', fn (Blueprint $table) =>
            $table->dropColumn(['inspected_on', 'inspection_document']));
    }
};
