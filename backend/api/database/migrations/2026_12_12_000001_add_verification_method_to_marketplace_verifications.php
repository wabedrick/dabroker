<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('marketplace_verifications', function (Blueprint $table): void {
            $table->string('verification_method', 24)->default('documents');
        });
    }

    public function down(): void
    {
        Schema::table('marketplace_verifications', fn (Blueprint $table) => $table->dropColumn('verification_method'));
    }
};
