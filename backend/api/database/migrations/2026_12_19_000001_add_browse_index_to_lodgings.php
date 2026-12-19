<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /** Every public lodging list filters on status = approved and is_available. */
    public function up(): void
    {
        Schema::table('lodgings', function (Blueprint $table): void {
            $table->index(['status', 'is_available'], 'lodgings_browse_index');
        });
    }

    public function down(): void
    {
        Schema::table('lodgings', function (Blueprint $table): void {
            $table->dropIndex('lodgings_browse_index');
        });
    }
};
