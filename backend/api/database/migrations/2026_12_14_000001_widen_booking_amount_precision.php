<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('bookings', function (Blueprint $table): void {
            $table->decimal('total_price', 15, 2)->change();
            $table->decimal('commission_amount', 15, 2)->nullable()->change();
        });
    }

    public function down(): void
    {
        if (DB::table('bookings')->where('total_price', '>', '99999999.99')
            ->orWhere('commission_amount', '>', '999999999999.99')->exists()) {
            throw new RuntimeException('Cannot shrink booking amounts while existing records exceed the old precision.');
        }
        Schema::table('bookings', function (Blueprint $table): void {
            $table->decimal('total_price', 10, 2)->change();
            $table->decimal('commission_amount', 14, 2)->nullable()->change();
        });
    }
};
