<?php

use App\Http\Controllers\API\AiPropertySearchController;
use App\Http\Controllers\API\AuthController;
use App\Http\Controllers\API\BuyerDashboardController;
use App\Http\Controllers\API\FavoriteNotificationController;
use App\Http\Controllers\API\FavoritePropertyController;
use App\Http\Controllers\API\InterestedBuyerController;
use App\Http\Controllers\API\LodgingBrowseController;
use App\Http\Controllers\API\NotificationCounterController;
use App\Http\Controllers\API\NotificationPreferenceController;
use App\Http\Controllers\API\OwnerDashboardController;
use App\Http\Controllers\API\OwnerPropertyController;
use App\Http\Controllers\API\OwnerPropertyInquiryController;
use App\Http\Controllers\API\OwnerPropertyMediaController;
use App\Http\Controllers\API\OwnerPropertyRoomController;
use App\Http\Controllers\API\PropertyApprovalController;
use App\Http\Controllers\API\PropertyBrowseController;
use App\Http\Controllers\API\PropertyInquiryController;
use App\Http\Controllers\API\PropertyInquiryMessageController;
use App\Models\Property;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

if (app()->environment('local', 'testing')) {
    Route::get('/debug-env', function () {
        $allKeys = array_keys($_SERVER);
        $awsKeys = array_filter($allKeys, fn ($key) => str_contains(strtoupper($key), 'AWS') || str_contains(strtoupper($key), 'R2') || str_contains(strtoupper($key), 'SECRET') || str_contains(strtoupper($key), 'KEY'));

        $result = [];
        foreach ($awsKeys as $key) {
            $result[$key] = empty($_SERVER[$key]) ? 'EMPTY' : 'SET (hidden)';
        }

        return response()->json([
            'AWS_ENDPOINT' => env('AWS_ENDPOINT'),
            'AWS_URL' => env('AWS_URL'),
            'AWS_DEFAULT_REGION' => env('AWS_DEFAULT_REGION'),
            'AWS_BUCKET' => env('AWS_BUCKET'),
            'detected_keys' => $result,
        ]);
    });

    Route::get('/v1/diag', function () {
        $results = [];

        // 1. Check DB connection
        try {
            \Illuminate\Support\Facades\DB::connection()->getPdo();
            $results['db_connection'] = 'OK ('.env('DB_CONNECTION').')';
        } catch (\Throwable $e) {
            $results['db_connection'] = 'FAILED: '.$e->getMessage();
        }

        // 2. Test full lodgings paginate (exactly what LodgingBrowseController does)
        try {
            $lodgings = \App\Models\Lodging::query()
                ->approved()
                ->where('is_available', true)
                ->with(['host.roles', 'host.permissions', 'media'])
                ->withAvg('ratings as average_rating', 'rating')
                ->withCount('ratings')
                ->orderByDesc('average_rating')
                ->latest()
                ->paginate(5);
            $results['lodgings_full_paginate'] = 'OK - total: '.$lodgings->total();
        } catch (\Throwable $e) {
            $results['lodgings_full_paginate'] = 'FAILED: '.$e->getMessage();
        }

        // 3. Test LodgingResource serialization
        try {
            $lodging = \App\Models\Lodging::query()
                ->approved()
                ->where('is_available', true)
                ->with(['host.roles', 'host.permissions', 'media'])
                ->withAvg('ratings as average_rating', 'rating')
                ->withCount('ratings')
                ->first();
            if ($lodging) {
                $resource = new \App\Http\Resources\LodgingResource($lodging);
                $arr = $resource->toArray(request());
                $results['lodgings_resource'] = 'OK - keys: '.implode(', ', array_keys($arr));
            } else {
                $results['lodgings_resource'] = 'NO_LODGINGS_FOUND';
            }
        } catch (\Throwable $e) {
            $results['lodgings_resource'] = 'FAILED: '.$e->getMessage();
        }

        // 4. Test full properties paginate (exactly what PropertyBrowseController does)
        try {
            $query = \App\Models\Property::query()->approved()->where('is_available', true);
            $query->where('category', 'rent');
            $query->orderByDesc('published_at')->orderByDesc('created_at');
            $paginator = $query->with(['owner:id,name,preferred_role', 'media'])->paginate(15);
            $paginator->getCollection()->loadMissing(['owner:id,name,preferred_role', 'media']);
            $results['properties_full_paginate'] = 'OK - total: '.$paginator->total();
        } catch (\Throwable $e) {
            $results['properties_full_paginate'] = 'FAILED: '.$e->getMessage();
        }

        // 5. Test PropertyResource serialization
        try {
            $prop = \App\Models\Property::query()
                ->approved()
                ->where('is_available', true)
                ->with(['owner:id,name,preferred_role', 'media'])
                ->first();
            if ($prop) {
                $resource = new \App\Http\Resources\PropertyResource($prop);
                $arr = $resource->toArray(request());
                $results['property_resource'] = 'OK';
            } else {
                $results['property_resource'] = 'NO_PROPERTIES_FOUND';
            }
        } catch (\Throwable $e) {
            $results['property_resource'] = 'FAILED: '.$e->getMessage();
        }

        // 6. Check disks
        try {
            $disk = config('filesystems.default');
            $mediaDisk = config('media-library.disk_name');
            $results['filesystem_disk'] = $disk;
            $results['media_disk'] = $mediaDisk;
        } catch (\Throwable $e) {
            $results['disk_config'] = 'FAILED: '.$e->getMessage();
        }

        return response()->json($results);
    });

    Route::get('/debug-upload', function () {
        try {
            $disk = Storage::disk('s3');
            $filename = 'test-'.Str::uuid().'.txt';
            $disk->put($filename, 'Hello world');
            $url = $disk->url($filename);

            return response()->json([
                'status' => 'success',
                'filename' => $filename,
                'url' => $url,
                'exists' => $disk->exists($filename),
            ]);
        } catch (\Throwable $e) {
            return response()->json([
                'status' => 'error',
                'message' => 'Upload test failed',
            ], 500);
        }
    });
}
use App\Models\User;
use Illuminate\Support\Facades\Artisan;

Route::prefix('v1')->group(function (): void {
    Route::get('photo-capabilities', fn () => response()->json(['ordering' => true, 'resumable_uploads' => true]));
    Route::get('marketplace/countries', [\App\Http\Controllers\API\MarketplaceCatalogController::class, 'countries'])->middleware('throttle:browse');
    Route::post('marketplace/webhooks/mock', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'webhook'])->middleware('throttle:60,1');
    Route::post('marketplace/webhooks/marzpay-sandbox', [\App\Http\Controllers\API\MarzPaySandboxController::class, 'webhook'])->middleware('throttle:60,1');
    Route::post('marketplace/webhooks/flutterwave', [\App\Http\Controllers\API\BookingPaymentController::class, 'webhook'])->middleware('throttle:120,1');
    Route::get('marketplace/catalog/{country}', [\App\Http\Controllers\API\MarketplaceCatalogController::class, 'show'])->middleware('throttle:browse');
    Route::get('properties', [PropertyBrowseController::class, 'index'])->middleware('throttle:browse');
    Route::get('properties/promoted', [PropertyBrowseController::class, 'promoted'])->middleware('throttle:60,1');
    Route::post('properties/ai-search', AiPropertySearchController::class)->middleware('throttle:10,1');
    Route::get('properties/{property:public_id}', [PropertyBrowseController::class, 'show'])->middleware('throttle:browse');

    Route::post('auth/register', [AuthController::class, 'register'])->middleware('throttle:10,1');
    Route::post('auth/email/resend', [AuthController::class, 'resendVerificationEmail'])->middleware('throttle:3,1');
    Route::post('auth/email/verify', [AuthController::class, 'verifyEmail'])->middleware('throttle:5,1');
    Route::post('auth/login', [AuthController::class, 'login'])->middleware('throttle:5,1');
    Route::post('auth/password/forgot', [AuthController::class, 'forgotPassword'])->middleware('throttle:3,1');
    Route::post('auth/password/reset', [AuthController::class, 'resetPassword'])->middleware('throttle:3,1');

    // Public lodging routes
    Route::get('lodgings', [LodgingBrowseController::class, 'index'])->middleware('throttle:browse');
    Route::get('lodgings/{lodging:public_id}', [LodgingBrowseController::class, 'show'])->middleware('throttle:browse');
    Route::get('lodgings/{lodging:public_id}/availability', [App\Http\Controllers\API\LodgingAvailabilityController::class, 'index'])->middleware('throttle:browse');

    if (app()->environment('local', 'testing')) {
        Route::get('/fix-images', function () {
            // Delete old demo properties so the seeder will regenerate them.
            // The DemoPropertySeeder avoids seeding if properties already exist for the Demo Host.
            $demoHost = User::where('email', 'demo.host@example.com')->first();
            if ($demoHost) {
                Property::where('owner_id', $demoHost->id)->forceDelete();
            }

            Artisan::call('db:seed', ['--class' => 'DemoPropertySeeder']);

            return response()->json(['message' => 'Properties re-seeded to S3 successfully!']);
        });
    }

    // What this server offers, so apps can hide what is switched off.
    Route::get('features', \App\Http\Controllers\API\FeatureController::class)->middleware('throttle:browse');
    Route::get('policies', [\App\Http\Controllers\API\PolicyController::class, 'show'])->middleware('throttle:browse');
    Route::get('ratings', [App\Http\Controllers\API\RatingController::class, 'index'])->middleware('throttle:browse');

    // Public auction routes
    Route::get('auctions', [App\Http\Controllers\API\AuctionController::class, 'index'])->middleware('throttle:browse');
    Route::get('auctions/{auction:public_id}', [App\Http\Controllers\API\AuctionController::class, 'show'])->middleware('throttle:browse');

    Route::middleware(['auth:sanctum', \App\Http\Middleware\EnsureActiveAccount::class])->group(function (): void {

        Route::prefix('marketplace')->group(function (): void {
            Route::post('marzpay-sandbox/subscription-checkouts', [\App\Http\Controllers\API\MarzPaySandboxController::class, 'prepare'])->middleware('throttle:10,1');
            Route::post('marzpay-sandbox/payments/{payment:public_id}/verify', [\App\Http\Controllers\API\MarzPaySandboxController::class, 'verify'])->middleware('throttle:10,1');
            Route::post('subscription-checkouts', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'prepare'])->middleware('throttle:10,1');
            Route::post('properties/{property:public_id}/promotion-checkouts', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'preparePromotion'])->middleware('throttle:10,1');
            Route::post('payments/{payment:public_id}/cancel', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'cancel'])->middleware('throttle:10,1');
            Route::get('payments/{payment:public_id}', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'show']);
            Route::get('promotions', [\App\Http\Controllers\API\ListingPromotionController::class, 'index']);
            Route::get('properties/{property:public_id}/promotion-catalog', [\App\Http\Controllers\API\ListingPromotionController::class, 'catalog']);
            Route::post('properties/{property:public_id}/included-boost', [\App\Http\Controllers\API\ListingPromotionController::class, 'store'])->middleware('throttle:10,1');
            Route::get('subscriptions', [\App\Http\Controllers\API\MarketplaceSubscriptionController::class, 'index']);
            Route::get('subscriptions/overview', [\App\Http\Controllers\API\MarketplaceSubscriptionController::class, 'overview']);
            Route::post('subscriptions/trial', [\App\Http\Controllers\API\MarketplaceSubscriptionController::class, 'trial'])->middleware('throttle:5,1');
            Route::put('subscriptions/listing-selection', [\App\Http\Controllers\API\MarketplaceSubscriptionController::class, 'selectListings'])->middleware('throttle:10,1');
            Route::get('subscriptions/listing-selection', [\App\Http\Controllers\API\MarketplaceSubscriptionController::class, 'listingOptions']);
            Route::post('subscriptions/{subscription:public_id}/cancel', [\App\Http\Controllers\API\MarketplaceSubscriptionController::class, 'cancel'])->middleware('throttle:10,1');
            Route::get('payments', [\App\Http\Controllers\API\MarketplacePaymentController::class, 'index']);
            Route::get('payout-account', [\App\Http\Controllers\API\HostPayoutAccountController::class, 'show']);
            Route::put('payout-account', [\App\Http\Controllers\API\HostPayoutAccountController::class, 'update'])->middleware('throttle:6,1');
            Route::get('verifications', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'index']);
            Route::get('ownership-requirements/{kind}/{subject}', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'requirements'])
                ->whereIn('kind', ['property', 'lodging'])->whereUuid('subject');
            Route::post('verifications', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'submit'])->middleware('throttle:6,1');
            Route::post('contact/send', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'sendContactCode'])->middleware('throttle:3,1,marketplace-contact-send');
            Route::post('contact/verify', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'verifyContact'])->middleware('throttle:6,1,marketplace-contact-verify');
            Route::post('owner-capabilities', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'enableOwnerCapabilities']);
            Route::get('organizations', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'index']);
            Route::post('organizations', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'store'])->middleware('throttle:6,1');
            Route::post('organizations/{id}/members', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'addMember'])->middleware('throttle:20,1');
            Route::get('organizations/{id}/members', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'members']);
            Route::delete('organizations/{id}/members/{userId}', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'revokeMember'])->whereNumber('userId');
            Route::get('organization-invitations', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'invitations']);
            Route::post('organization-invitations/{id}/accept', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'acceptInvitation'])
                ->whereUuid('id')->middleware('throttle:20,1');
            Route::post('organization-invitations/{id}/decline', [\App\Http\Controllers\API\PropertyOrganizationController::class, 'declineInvitation'])
                ->whereUuid('id')->middleware('throttle:20,1');
        });

        Route::middleware(\App\Http\Middleware\RequireAdministrator::class)->group(function (): void {
            Route::prefix('admin/marketplace')->middleware(['can:marketplace.manage_rollout', 'throttle:30,1'])->group(function (): void {
                Route::get('feature-flags', [\App\Http\Controllers\API\MarketplaceRolloutController::class, 'flags']);
                Route::put('feature-flags/{scope}/{feature}', [\App\Http\Controllers\API\MarketplaceRolloutController::class, 'setFlag']);
            });
            Route::prefix('admin/marketplace')->middleware(['can:marketplace.manage_entitlements', 'throttle:30,1'])->group(function (): void {
                Route::get('listing-allowances', [\App\Http\Controllers\API\MarketplaceRolloutController::class, 'allowances']);
                Route::post('listing-allowances', [\App\Http\Controllers\API\MarketplaceRolloutController::class, 'grant']);
                Route::delete('listing-allowances/{id}', [\App\Http\Controllers\API\MarketplaceRolloutController::class, 'revoke'])->whereUuid('id');
            });
            Route::post('admin/marketplace/payments/{payment:public_id}/refunds', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'refund'])
                ->middleware(['can:marketplace.manage_billing', 'throttle:10,1']);
            Route::get('admin/marketplace/payments', [\App\Http\Controllers\API\SubscriptionBillingController::class, 'adminIndex'])
                ->middleware(['can:marketplace.manage_billing', 'throttle:30,1']);
            Route::prefix('admin/marketplace/settlements')->middleware(['can:marketplace.manage_billing', 'throttle:30,1'])->group(function (): void {
                Route::get('/', [\App\Http\Controllers\API\Admin\BookingSettlementController::class, 'index']);
                Route::post('{settlement:public_id}/payout', [\App\Http\Controllers\API\Admin\BookingSettlementController::class, 'payout']);
                Route::post('{settlement:public_id}/refund', [\App\Http\Controllers\API\Admin\BookingSettlementController::class, 'refund']);
                Route::post('{settlement:public_id}/resolve', [\App\Http\Controllers\API\Admin\BookingSettlementController::class, 'resolve']);
            });

            Route::prefix('admin/marketplace')->middleware('can:admin.manage_settings')->group(function (): void {
                Route::get('catalog', [\App\Http\Controllers\API\MarketplaceCatalogController::class, 'adminIndex']);
                Route::put('countries/{country}/ownership-requirements', [\App\Http\Controllers\API\MarketplaceEvidenceRequirementController::class, 'update']);
                Route::put('countries/{country}', [\App\Http\Controllers\API\MarketplaceCatalogController::class, 'updateCountry']);
                Route::put('countries/{country}/offers/{code}', [\App\Http\Controllers\API\MarketplaceCatalogController::class, 'updateOffer']);
            });
            Route::prefix('admin/moderation')->middleware(['can:admin.verify_users', 'throttle:60,1,moderation'])->group(function (): void {
                Route::get('reports', [\App\Http\Controllers\API\Admin\ModerationReportController::class, 'index']);
                Route::patch('reports/{id}', [\App\Http\Controllers\API\Admin\ModerationReportController::class, 'review'])->whereUuid('id');
            });
            Route::prefix('admin/marketplace')->middleware('can:admin.verify_users')->group(function (): void {
                Route::get('reports', [\App\Http\Controllers\API\PropertyReportController::class, 'index']);
                Route::patch('reports/{id}', [\App\Http\Controllers\API\PropertyReportController::class, 'review']);
                Route::get('verifications', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'reviewQueue']);
                Route::post('properties/{property:public_id}/verify-owner-in-person', \App\Http\Controllers\API\SuperAdminOwnerVerificationController::class)->middleware('throttle:10,1');
                Route::post('lodgings/{lodging:public_id}/verify-in-person', \App\Http\Controllers\API\SuperAdminLodgingVerificationController::class)->middleware('throttle:10,1');
                Route::patch('verifications/{id}', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'decide']);
                Route::get('verifications/{id}/documents/{evidence}', [\App\Http\Controllers\API\MarketplaceVerificationController::class, 'download']);
            });

        });

        Route::post('auth/logout', [AuthController::class, 'logout']);
        Route::get('profile', [AuthController::class, 'me']);
        Route::put('profile', [AuthController::class, 'updateProfile'])->middleware('throttle:20,1');
        Route::post('profile/photo', [AuthController::class, 'updatePhoto'])->middleware([\App\Http\Middleware\RequirePolicyAcceptance::class, 'throttle:20,1']);
        Route::delete('profile/photo', [AuthController::class, 'removePhoto'])->middleware('throttle:20,1');

        Route::get('account/deletion', [\App\Http\Controllers\API\AccountDeletionController::class, 'show'])->middleware('throttle:30,1,account-deletion-check');
        Route::post('account/deletion', [\App\Http\Controllers\API\AccountDeletionController::class, 'destroy'])->middleware('throttle:5,10,account-deletion');
        Route::post('policies/accept', [\App\Http\Controllers\API\PolicyController::class, 'accept'])->middleware('throttle:20,1,policies');
        Route::get('blocks', [\App\Http\Controllers\API\UserBlockController::class, 'index']);
        Route::post('blocks', [\App\Http\Controllers\API\UserBlockController::class, 'store'])->middleware('throttle:20,1,blocks');
        Route::delete('blocks/{user}', [\App\Http\Controllers\API\UserBlockController::class, 'destroy'])->whereNumber('user')->middleware('throttle:20,1,blocks');
        Route::post('reports', [\App\Http\Controllers\API\ContentReportController::class, 'store'])->middleware('throttle:reports');

        Route::prefix('notifications')->group(function (): void {
            Route::get('preferences', [NotificationPreferenceController::class, 'show']);
            Route::put('preferences', [NotificationPreferenceController::class, 'update']);
            Route::get('/', [App\Http\Controllers\API\NotificationInboxController::class, 'index']);
            Route::post('read-all', [App\Http\Controllers\API\NotificationInboxController::class, 'readAll']);
            Route::post('{id}/read', [App\Http\Controllers\API\NotificationInboxController::class, 'read'])->whereUuid('id');
            Route::get('counters', NotificationCounterController::class);
            Route::post('favorites/acknowledge', [FavoriteNotificationController::class, 'acknowledge']);
            Route::post('device-token', [App\Http\Controllers\API\DeviceTokenController::class, 'update'])->middleware('throttle:20,1');
        });

        Route::post('properties/{property:public_id}/reports', [\App\Http\Controllers\API\PropertyReportController::class, 'store'])
            ->middleware('throttle:reports');

        Route::post('properties/{property:public_id}/contact', [PropertyInquiryController::class, 'store'])
            ->middleware([\App\Http\Middleware\RequirePolicyAcceptance::class, 'throttle:5,1']);

        Route::post('ratings', [App\Http\Controllers\API\RatingController::class, 'store'])->middleware([\App\Http\Middleware\RequirePolicyAcceptance::class, 'throttle:10,1']);

        Route::get('inquiries', [PropertyInquiryController::class, 'index']);
        Route::get('inquiries/{inquiry:public_id}', [PropertyInquiryController::class, 'show']);
        Route::post('inquiries/{inquiry:public_id}/messages', [PropertyInquiryMessageController::class, 'store'])->middleware([\App\Http\Middleware\RequirePolicyAcceptance::class, 'throttle:30,1']);
        Route::post('inquiries/{inquiry:public_id}/read', [PropertyInquiryMessageController::class, 'markRead']);

        Route::prefix('host')->middleware(['throttle:manage-listings', \App\Http\Middleware\RequirePolicyAcceptance::class, \App\Http\Middleware\RequireOrganizationListingAuthorization::class])->group(function (): void {
            Route::get('lodgings', [App\Http\Controllers\API\HostLodgingController::class, 'index']);
            Route::get('lodgings/{lodging:public_id}', [App\Http\Controllers\API\HostLodgingController::class, 'show']);
            Route::post('lodgings', [App\Http\Controllers\API\HostLodgingController::class, 'store']);
            Route::match(['put', 'patch'], 'lodgings/{lodging:public_id}', [App\Http\Controllers\API\HostLodgingController::class, 'update']);
            Route::delete('lodgings/{lodging:public_id}', [App\Http\Controllers\API\HostLodgingController::class, 'destroy']);

            Route::post('lodgings/{lodging:public_id}/media', [App\Http\Controllers\API\HostLodgingMediaController::class, 'store']);
            Route::put('lodgings/{lodging:public_id}/media/order', [App\Http\Controllers\API\HostLodgingMediaController::class, 'order']);
            Route::delete('lodgings/{lodging:public_id}/media/{media}', [App\Http\Controllers\API\HostLodgingMediaController::class, 'destroy']);
        });

        Route::prefix('owner')->middleware(['throttle:manage-listings', \App\Http\Middleware\RequirePolicyAcceptance::class, \App\Http\Middleware\RequireOrganizationListingAuthorization::class, \App\Http\Middleware\LockListingDuringAuction::class])->group(function (): void {
            Route::get('dashboard', OwnerDashboardController::class);
            Route::get('statistics', \App\Http\Controllers\API\OwnerStatisticsController::class)->middleware('throttle:30,1');

            Route::get('properties', [OwnerPropertyController::class, 'index']);
            Route::post('properties', [OwnerPropertyController::class, 'store']);
            Route::match(['put', 'patch'], 'properties/{property:public_id}', [OwnerPropertyController::class, 'update']);
            Route::delete('properties/{property:public_id}', [OwnerPropertyController::class, 'destroy']);

            Route::post('properties/{property:public_id}/media', [OwnerPropertyMediaController::class, 'store']);
            Route::put('properties/{property:public_id}/media/order', [OwnerPropertyMediaController::class, 'order']);
            Route::delete('properties/{property:public_id}/media/{media}', [OwnerPropertyMediaController::class, 'destroy']);

            Route::get('properties/{property:public_id}/rooms', [OwnerPropertyRoomController::class, 'index']);
            Route::post('properties/{property:public_id}/rooms', [OwnerPropertyRoomController::class, 'store']);
            Route::match(['put', 'patch'], 'properties/{property:public_id}/rooms/{room:public_id}', [OwnerPropertyRoomController::class, 'update']);
            Route::delete('properties/{property:public_id}/rooms/{room:public_id}', [OwnerPropertyRoomController::class, 'destroy']);

            Route::post('properties/{property:public_id}/rooms/{room:public_id}/media', [\App\Http\Controllers\API\OwnerPropertyRoomMediaController::class, 'store']);
            Route::delete('properties/{property:public_id}/rooms/{room:public_id}/media/{media:uuid}', [\App\Http\Controllers\API\OwnerPropertyRoomMediaController::class, 'destroy']);

            Route::get('inquiries', [OwnerPropertyInquiryController::class, 'index']);
            Route::get('inquiries/{inquiry:public_id}', [OwnerPropertyInquiryController::class, 'show']);
            Route::post('inquiries/{inquiry:public_id}/read', [PropertyInquiryMessageController::class, 'markRead']);

            Route::get('interested-buyers', [InterestedBuyerController::class, 'index']);
            Route::post('interested-buyers/{favorite:public_id}/read', [InterestedBuyerController::class, 'markRead']);
        });

        Route::prefix('buyer')->group(function (): void {
            Route::get('dashboard', BuyerDashboardController::class);
        });

        Route::prefix('admin')
            ->middleware([\App\Http\Middleware\RequireAdministrator::class, 'can:properties.approve'])
            ->name('admin.')
            ->group(function (): void {
                Route::get('dashboard/stats', [App\Http\Controllers\API\Admin\AdminDashboardController::class, 'stats']);
                Route::get('dashboard/analytics', [App\Http\Controllers\API\Admin\AdminDashboardController::class, 'analytics']);

                Route::get('deletion-requests', [App\Http\Controllers\API\Admin\DeletionRequestController::class, 'index']);
                Route::post('deletion-requests', [App\Http\Controllers\API\Admin\DeletionRequestController::class, 'store'])->middleware('throttle:20,1');
                Route::patch('deletion-requests/{id}', [App\Http\Controllers\API\Admin\DeletionRequestController::class, 'decide'])->middleware('throttle:20,1');

                Route::middleware('can:admin.manage_users')->group(function (): void {
                    Route::apiResource('users', App\Http\Controllers\API\Admin\AdminUserController::class)
                        ->only(['index', 'show', 'destroy']);
                    Route::match(['put', 'patch'], 'users/{user}', [App\Http\Controllers\API\Admin\AdminUserController::class, 'update']);
                    Route::post('users/{user}/ban', [App\Http\Controllers\API\Admin\AdminUserController::class, 'ban']);
                    Route::post('users/{user}/activate', [App\Http\Controllers\API\Admin\AdminUserController::class, 'activate']);
                    Route::post('users/{user}/promote', [App\Http\Controllers\API\Admin\AdminUserController::class, 'promote']);
                });

                Route::apiResource('properties', App\Http\Controllers\API\Admin\AdminPropertyController::class)->only(['index', 'show']);
                Route::post('properties/{property:public_id}/approve', [PropertyApprovalController::class, 'approve']);
                Route::post('properties/{property:public_id}/reject', [PropertyApprovalController::class, 'reject']);

                Route::apiResource('lodgings', App\Http\Controllers\API\Admin\AdminLodgingController::class)->only(['index', 'show']);
                Route::post('lodgings/{lodging:public_id}/approve', [App\Http\Controllers\API\Admin\LodgingApprovalController::class, 'approve']);
                Route::post('lodgings/{lodging:public_id}/reject', [App\Http\Controllers\API\Admin\LodgingApprovalController::class, 'reject']);

                Route::get('moderation-logs', [App\Http\Controllers\API\Admin\AdminModerationLogController::class, 'index']);
            });

        Route::prefix('favorites')
            ->group(function (): void {
                Route::get('lodgings', [\App\Http\Controllers\API\FavoriteLodgingController::class, 'index']);
                Route::post('lodgings/{lodging:public_id}', [\App\Http\Controllers\API\FavoriteLodgingController::class, 'store']);
                Route::delete('lodgings/{lodging:public_id}', [\App\Http\Controllers\API\FavoriteLodgingController::class, 'destroy']);
                Route::get('properties', [FavoritePropertyController::class, 'index']);
                Route::post('properties/{property:public_id}', [FavoritePropertyController::class, 'store']);
                Route::delete('properties/{property:public_id}', [FavoritePropertyController::class, 'destroy']);
            });

        // Lodging routes (authenticated)
        Route::prefix('host')->middleware(['throttle:manage-listings', \App\Http\Middleware\RequirePolicyAcceptance::class, \App\Http\Middleware\RequireOrganizationListingAuthorization::class])->group(function (): void {
            Route::apiResource('lodgings.rooms', App\Http\Controllers\API\HostLodgingRoomController::class)
                ->scoped(['lodging' => 'public_id', 'room' => 'public_id'])
                ->except(['show', 'edit', 'create']);

            Route::post('lodgings/{lodging:public_id}/rooms/{room:public_id}/media', [App\Http\Controllers\API\HostLodgingRoomMediaController::class, 'store']);
            Route::delete('lodgings/{lodging:public_id}/rooms/{room:public_id}/media/{media}', [App\Http\Controllers\API\HostLodgingRoomMediaController::class, 'destroy']);

            Route::get('lodgings/{lodging:public_id}/availability', [App\Http\Controllers\API\HostLodgingAvailabilityController::class, 'index']);
            Route::put('lodgings/{lodging:public_id}/availability', [App\Http\Controllers\API\HostLodgingAvailabilityController::class, 'update']);

            // Host Bookings
            Route::get('bookings', [App\Http\Controllers\API\HostBookingController::class, 'index']);
            Route::post('bookings/{booking:public_id}/approve', [App\Http\Controllers\API\HostBookingController::class, 'approve']);
            Route::post('bookings/{booking:public_id}/reject', [App\Http\Controllers\API\HostBookingController::class, 'reject']);
        });

        // Booking routes
        Route::get('bookings/{booking:public_id}/inquiry', [App\Http\Controllers\API\BookingInquiryController::class, 'show']);
        Route::apiResource('bookings', App\Http\Controllers\API\BookingController::class)->only(['index', 'show']);
        Route::post('bookings', [App\Http\Controllers\API\BookingController::class, 'store'])->middleware('throttle:10,1')->name('bookings.store');
        Route::post('bookings/{booking:public_id}/payment', [App\Http\Controllers\API\BookingPaymentController::class, 'store'])->middleware('throttle:10,1');
        Route::post('bookings/{booking:public_id}/payment/verify', [App\Http\Controllers\API\BookingPaymentController::class, 'verify'])->middleware('throttle:20,1');
        Route::post('bookings/{booking:public_id}/arrival', [App\Http\Controllers\API\BookingPaymentController::class, 'arrive'])->middleware('throttle:10,1');
        Route::post('bookings/{booking:public_id}/problem', [App\Http\Controllers\API\BookingPaymentController::class, 'problem'])->middleware('throttle:5,1');
        Route::match(['put', 'patch'], 'bookings/{booking}', [App\Http\Controllers\API\BookingController::class, 'update'])->middleware('throttle:20,1')->name('bookings.update');

        // Auction routes
        Route::post('auctions', [App\Http\Controllers\API\AuctionController::class, 'store'])->middleware('throttle:10,1');
        Route::post('auctions/{auction:public_id}/bid', [App\Http\Controllers\API\AuctionController::class, 'placeBid'])
            ->middleware('throttle:30,1');
    });
});
