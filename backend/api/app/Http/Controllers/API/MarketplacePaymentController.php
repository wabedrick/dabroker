<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\MarketplacePaymentIntent;
use Illuminate\Http\Request;

class MarketplacePaymentController extends Controller
{
    public function index(Request $request)
    {
        $payments = MarketplacePaymentIntent::where('user_id', $request->user()->id)
            ->latest('id')->paginate(20, ['public_id', 'amount_minor', 'currency', 'status', 'created_at', 'verified_at']);

        return response()->json($payments)->header('Cache-Control', 'private, no-store');
    }
}
