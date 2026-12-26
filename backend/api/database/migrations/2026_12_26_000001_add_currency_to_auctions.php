<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /** Auctions keep the currency their bids were placed in. */
    public function up(): void
    {
        Schema::table('auctions', function (Blueprint $table) {
            $table->string('currency', 3)->default('UGX');
        });
        DB::table('auctions')->update(['currency' => DB::raw(
            "COALESCE((SELECT UPPER(properties.currency) FROM properties WHERE properties.id = auctions.property_id), 'UGX')"
        )]);
    }

    public function down(): void
    {
        Schema::table('auctions', function (Blueprint $table) {
            $table->dropColumn('currency');
        });
    }
};
