<?php

use App\Http\Controllers\DeleteAccountPageController;
use App\Http\Middleware\ShowPublishedPolicies;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;

Route::get('/', function () {
    return view('welcome');
});

Route::get('/ready', function () {
    try {
        DB::select('SELECT 1');
        Cache::get('scheduler:last_success');
    } catch (Throwable $error) {
        report($error);

        return response()->json(['status' => 'unavailable'], 503);
    }

    return response()->json(['status' => 'ready']);
})->withoutMiddleware([
    \Illuminate\Foundation\Http\Middleware\ValidateCsrfToken::class,
    \Illuminate\Session\Middleware\StartSession::class,
    \Illuminate\View\Middleware\ShareErrorsFromSession::class,
]);

// Public pages the app stores link to. They must open without an account.
Route::middleware(ShowPublishedPolicies::class)->group(function (): void {
    Route::view('/terms-and-conditions', 'legal.terms');
    Route::view('/privacy-policy', 'legal.privacy');
    Route::view('/community-guidelines', 'legal.guidelines');
    Route::view('/refund-policy', 'legal.refunds');
});
Route::redirect('/terms', '/terms-and-conditions', 301);
Route::redirect('/privacy', '/privacy-policy', 301);
Route::view('/support', 'legal.support');
Route::get('/delete-account', [DeleteAccountPageController::class, 'show']);
Route::post('/delete-account/code', [DeleteAccountPageController::class, 'sendCode'])->middleware('throttle:5,10,delete-account-code');
Route::post('/delete-account/confirm', [DeleteAccountPageController::class, 'confirm'])->middleware('throttle:10,10,delete-account-confirm');

// Where Flutterwave sends a guest after its payment page. It claims nothing about the
// outcome, because anyone can open this address.
Route::view('/payments/return', 'payment-return')->withoutMiddleware([
    \Illuminate\Session\Middleware\StartSession::class,
    \Illuminate\View\Middleware\ShareErrorsFromSession::class,
    \Illuminate\Foundation\Http\Middleware\ValidateCsrfToken::class,
]);
