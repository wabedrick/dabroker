<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Payment\FlutterwaveWebhookRequest;
use App\Models\Booking;
use App\Services\BookingPaymentService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class BookingPaymentController extends Controller
{
    public function __construct(private readonly BookingPaymentService $payments) {}

    /** Opens, or reopens, the payment page. */
    public function store(Request $request, Booking $booking): JsonResponse
    {
        $url = $this->payments->checkout($booking, $request->user());

        return $this->respond($request, $booking, ['checkout_url' => $url]);
    }

    /** Checks with Flutterwave whether the booking has been paid. */
    public function verify(Request $request, Booking $booking): JsonResponse
    {
        abort_unless((int) $booking->user_id === (int) $request->user()->id, 403);
        if ($booking->payment?->status === 'pending') {
            $this->payments->check($booking->payment);
        }

        return $this->respond($request, $booking);
    }

    public function webhook(FlutterwaveWebhookRequest $request): JsonResponse
    {
        if ($request->input('event') === 'charge.completed'
            && is_string($request->input('data.tx_ref')) && is_scalar($request->input('data.id'))) {
            $this->payments->handleCallback($request->input('data.tx_ref'), (string) $request->input('data.id'));
        }

        return response()->json(['received' => true]);
    }

    private function respond(Request $request, Booking $booking, array $extra = []): JsonResponse
    {
        return response()->json(['data' => [
            ...$this->payments->summary($booking->unsetRelation('payment'), $request->user()), ...$extra,
        ]])->header('Cache-Control', 'private, no-store');
    }
}
