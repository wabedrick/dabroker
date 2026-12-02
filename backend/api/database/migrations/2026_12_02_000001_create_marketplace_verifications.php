<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('property_organizations', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('representative_id')->constrained('users')->restrictOnDelete();
            $table->string('legal_name', 180);
            $table->timestamps();
        });

        Schema::create('property_organization_members', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('property_organization_id')->constrained(indexName: 'organization_members_org_fk')->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->restrictOnDelete();
            $table->timestamp('revoked_at')->nullable();
            $table->timestamps();
            $table->unique(['property_organization_id', 'user_id'], 'organization_member_unique');
        });

        Schema::create('marketplace_verifications', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('submitted_by')->constrained('users')->restrictOnDelete();
            $table->string('kind', 24);
            $table->string('status', 16)->default('pending')->index();
            $table->foreignId('property_id')->nullable()->constrained()->nullOnDelete();
            $table->foreignId('lodging_id')->nullable()->constrained()->nullOnDelete();
            $table->foreignId('organization_id')->nullable()->constrained('property_organizations')->nullOnDelete();
            $table->foreignId('member_id')->nullable()->constrained('property_organization_members')->nullOnDelete();
            $table->foreignId('reviewed_by')->nullable()->constrained('users')->restrictOnDelete();
            $table->string('subject_fingerprint', 64)->nullable();
            $table->text('notes')->nullable();
            $table->string('consent_version', 24)->default('v1');
            $table->text('decision_reason')->nullable();
            $table->timestamp('reviewed_at')->nullable();
            $table->index(['submitted_by', 'kind', 'status'], 'marketplace_verification_submitter');
            $table->timestamps();
        });

        Schema::create('marketplace_evidence', function (Blueprint $table): void {
            $table->id();
            $table->uuid('public_id')->unique();
            $table->foreignId('verification_id')->constrained('marketplace_verifications')->cascadeOnDelete();
            $table->string('disk', 60);
            $table->string('path');
            $table->string('content_type', 80);
            $table->timestamps();
        });

        Schema::table('users', function (Blueprint $table): void {
            $table->string('marketplace_phone_proof', 64)->nullable();
            $table->string('marketplace_email_proof', 64)->nullable();
        });

        foreach (['properties', 'lodgings'] as $listing) {
            Schema::table($listing, function (Blueprint $table): void {
                $table->foreignId('property_organization_id')->nullable()->constrained()->restrictOnDelete();
            });
        }
    }

    public function down(): void
    {
        foreach (['properties', 'lodgings'] as $listing) {
            Schema::table($listing, fn (Blueprint $table) => $table->dropConstrainedForeignId('property_organization_id'));
        }
        Schema::table('users', fn (Blueprint $table) => $table->dropColumn(['marketplace_phone_proof', 'marketplace_email_proof']));
        Schema::dropIfExists('marketplace_evidence');
        Schema::dropIfExists('marketplace_verifications');
        Schema::dropIfExists('property_organization_members');
        Schema::dropIfExists('property_organizations');
    }
};
