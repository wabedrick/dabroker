<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Staff are now invited and must accept before they get access. Existing
 * staff records predate invitations, so they are treated as accepted when
 * they were created and nobody loses access.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('property_organization_members', function (Blueprint $table): void {
            $table->timestamp('accepted_at')->nullable()->after('user_id');
        });

        DB::table('property_organization_members')
            ->whereNull('accepted_at')
            ->update(['accepted_at' => DB::raw('COALESCE(created_at, CURRENT_TIMESTAMP)')]);
    }

    public function down(): void
    {
        Schema::table('property_organization_members', function (Blueprint $table): void {
            $table->dropColumn('accepted_at');
        });
    }
};
