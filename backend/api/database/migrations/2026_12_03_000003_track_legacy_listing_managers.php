<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('users', fn (Blueprint $table) => $table->boolean('legacy_listing_manager')->default(false));
        $legacy = ['broker', 'traditional_broker', 'agent'];
        $roleHolders = DB::table('model_has_roles')->join('roles', 'roles.id', '=', 'model_has_roles.role_id')
            ->where('model_type', App\Models\User::class)->whereIn('roles.name', $legacy)->select('model_id');
        DB::table('users')->whereIn('preferred_role', $legacy)->orWhereIn('id', $roleHolders)
            ->update(['legacy_listing_manager' => true]);
    }

    public function down(): void
    {
        Schema::table('users', fn (Blueprint $table) => $table->dropColumn('legacy_listing_manager'));
    }
};
