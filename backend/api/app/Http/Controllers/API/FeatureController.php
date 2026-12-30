<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Services\FlutterwaveClient;
use Illuminate\Http\JsonResponse;

/** What is switched on. Hiding a button is a courtesy: every action checks again for itself. */
class FeatureController extends Controller
{
    public function __invoke(FlutterwaveClient $flutterwave): JsonResponse
    {
        return response()->json(['data' => [
            'online_payments' => $flutterwave->configured(),
            'digital_purchases' => (bool) config('marketplace.digital_purchases_enabled'),
        ]]);
    }
}
