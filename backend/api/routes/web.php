<?php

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

// Where Flutterwave sends a guest after its payment page. It claims nothing about the
// outcome, because anyone can open this address.
Route::view('/payments/return', 'payment-return')->withoutMiddleware([
    \Illuminate\Session\Middleware\StartSession::class,
    \Illuminate\View\Middleware\ShareErrorsFromSession::class,
    \Illuminate\Foundation\Http\Middleware\ValidateCsrfToken::class,
]);
