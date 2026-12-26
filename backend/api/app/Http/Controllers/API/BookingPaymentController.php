<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Payment\FlutterwaveWebhookRequest;
use App\Models\Booking;
use App\Services\BookingPaymentService;
use App\Services\BookingSettlementService;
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

    /** The guest confirms they arrived. */
    public function arrive(Request $request, Booking $booking, BookingSettlementService $settlements): JsonResponse
    {
        $settlements->confirmArrival($booking, $request->user());

        return $this->respond($request, $booking);
    }

    /** The guest reports a problem, which holds the host's payout until staff decide. */
    public function problem(Request $request, Booking $booking, BookingSettlementService $settlements): JsonResponse
    {
        $data = $request->validate(['problem' => 'required|string|min:10|max:2000']);
        $settlements->reportProblem($booking, $request->user(), $data['problem']);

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
            ...$this->payments->summary($booking->refresh()->unsetRelation('payment')->unsetRelation('settlement'), $request->user()), ...$extra,
        ]])->header('Cache-Control', 'private, no-store');
    }
}
