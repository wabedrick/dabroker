<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', fn (Blueprint $table) => $table->softDeletes());
        Schema::create('moderation_deletion_requests', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->string('target_type', 20);
            $table->unsignedBigInteger('target_id');
            $table->string('target_key');
            $table->string('target_label');
            $table->foreignId('requested_by')->constrained('users');
            $table->text('reason');
            $table->string('status', 20)->default('pending')->index();
            $table->string('pending_key')->nullable()->unique();
            $table->foreignId('reviewed_by')->nullable()->constrained('users');
            $table->text('decision_reason')->nullable();
            $table->timestamp('reviewed_at')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('moderation_deletion_requests');
        Schema::table('users', fn (Blueprint $table) => $table->dropSoftDeletes());
    }
};
