<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Owners could set a publication date in the future, which pinned their
     * listing above every newer one. Those listings get their approval date;
     * ones never approved get theirs when staff approve them.
     */
    public function up(): void
    {
        DB::table('properties')->where('published_at', '>', now())
            ->update(['published_at' => DB::raw('approved_at')]);
    }

    public function down(): void
    {
        // The dates replaced were never valid, so there is nothing to restore.
    }
};
