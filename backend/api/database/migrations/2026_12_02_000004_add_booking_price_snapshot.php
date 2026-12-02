<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('bookings', function (Blueprint $table): void {
            $table->char('price_currency', 3)->nullable();
            $table->unsignedSmallInteger('commission_basis_points')->nullable();
            $table->decimal('commission_amount', 14, 2)->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('bookings', fn (Blueprint $table) =>
            $table->dropColumn(['price_currency', 'commission_basis_points', 'commission_amount']));
    }
};
