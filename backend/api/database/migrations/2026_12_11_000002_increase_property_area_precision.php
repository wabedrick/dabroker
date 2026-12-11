<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('properties', function (Blueprint $table) {
            $table->decimal('size', 16, 8)->nullable()->change();
        });
    }

    public function down(): void
    {
        // Retain the wider column: shrinking it would silently round existing plots.
    }
};
