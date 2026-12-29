<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Proof that a deletion happened. It holds no name or contact details.
        Schema::create('account_deletions', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('user_id')->unique()->constrained()->restrictOnDelete();
            $table->string('channel', 10);
            $table->string('status', 20);
            $table->json('summary')->nullable();
            $table->timestamp('completed_at')->nullable();
            $table->timestamps();
        });

        // Stored files still to be removed. A row goes away once its file has.
        Schema::create('account_deletion_files', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('account_deletion_id')->constrained()->cascadeOnDelete();
            $table->string('disk', 60);
            $table->string('path', 1024);
            $table->unsignedInteger('attempts')->default(0);
            $table->string('last_error', 120)->nullable();
            $table->timestamps();
        });

        Schema::create('user_blocks', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('blocker_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('blocked_id')->constrained('users')->cascadeOnDelete();
            $table->timestamps();
            $table->unique(['blocker_id', 'blocked_id']);
        });

        Schema::create('policy_acceptances', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('version', 24);
            $table->timestamp('accepted_at');
            $table->timestamps();
            $table->unique(['user_id', 'version']);
        });

        // Property reports grow to cover every kind of content people can post.
        Schema::table('property_reports', function (Blueprint $table): void {
            $table->unsignedBigInteger('property_id')->nullable()->change();
        });
        Schema::table('property_reports', function (Blueprint $table): void {
            $table->string('subject_type', 16)->default('property');
            $table->unsignedBigInteger('subject_id')->nullable();
            $table->foreignId('subject_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->json('snapshot')->nullable();
            $table->string('action_taken', 24)->nullable();
            $table->timestamp('reviewed_at')->nullable();
        });
        DB::table('property_reports')->whereNull('subject_id')->update([
            'subject_id' => DB::raw('property_id'),
            'subject_user_id' => DB::raw('(select owner_id from properties where properties.id = property_reports.property_id)'),
        ]);
        Schema::table('property_reports', function (Blueprint $table): void {
            $table->unique(['subject_type', 'subject_id', 'reported_by'], 'property_reports_subject_reporter');
        });
    }

    public function down(): void
    {
        // Reports about other content are kept, so the old column stays nullable.
        Schema::table('property_reports', function (Blueprint $table): void {
            $table->dropUnique('property_reports_subject_reporter');
        });
        Schema::table('property_reports', function (Blueprint $table): void {
            $table->dropConstrainedForeignId('subject_user_id');
            $table->dropColumn(['subject_type', 'subject_id', 'snapshot', 'action_taken', 'reviewed_at']);
        });
        Schema::dropIfExists('policy_acceptances');
        Schema::dropIfExists('user_blocks');
        Schema::dropIfExists('account_deletion_files');
        Schema::dropIfExists('account_deletions');
    }
};
