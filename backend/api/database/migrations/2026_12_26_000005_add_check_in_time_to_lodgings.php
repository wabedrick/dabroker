<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /** Local time as "HH:MM". Null uses the default in config/bookings.php. */
    public function up(): void
    {
        Schema::table('lodgings', function (Blueprint $table): void {
            $table->char('check_in_time', 5)->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('lodgings', function (Blueprint $table): void {
            $table->dropColumn('check_in_time');
        });
    }
};
