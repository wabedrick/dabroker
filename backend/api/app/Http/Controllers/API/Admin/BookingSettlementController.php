<?php

namespace App\Http\Controllers\API\Admin;

use App\Http\Controllers\Controller;
use App\Models\BookingSettlement;
use App\Models\HostPayoutAccount;
use App\Models\ModerationLog;
use App\Models\User;
use App\Services\BookingSettlementService;
use App\Services\FlutterwaveClient;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/** Staff decisions about the money of paid stays. */
class BookingSettlementController extends Controller
{
    public function __construct(private readonly BookingSettlementService $settlements) {}

    public function index(Request $request): JsonResponse
    {
        $data = $request->validate(['view' => 'nullable|in:open,upcoming,done', 'page' => 'nullable|integer|min:1']);
        $due = fn ($query) => $query->where('payout_status', 'pending')->where('payout_due_at', '<=', now());
        $page = BookingSettlement::query()
            ->when(($data['view'] ?? 'open') === 'open', fn ($query) => $query->where(fn ($any) => $any
                ->where('refund_status', 'due')->orWhere('payout_status', 'held')->orWhere($due)))
            ->when(($data['view'] ?? '') === 'upcoming', fn ($query) => $query->where('payout_status', 'pending')->where('payout_due_at', '>', now()))
            ->when(($data['view'] ?? '') === 'done', fn ($query) => $query->whereIn('payout_status', ['sent', 'none'])->whereIn('refund_status', ['sent', 'none']))
            ->with(['payment', 'booking' => fn ($booking) => $booking->with(['user:id,name', 'lodging' => fn ($lodging) => $lodging->withTrashed()->with('host:id,name')])])
            ->orderBy('payout_due_at')->orderBy('id')->paginate(20);
        $hosts = $page->getCollection()->map(fn ($settlement) => $settlement->booking->lodging->host_id)->unique();
        $accounts = HostPayoutAccount::whereIn('user_id', $hosts)->get()->keyBy('user_id');
        $sent = BookingSettlement::where('payout_status', 'sent')->join('bookings', 'bookings.id', '=', 'booking_settlements.booking_id')
            ->join('lodgings', 'lodgings.id', '=', 'bookings.lodging_id')->whereIn('lodgings.host_id', $hosts)
            ->groupBy('lodgings.host_id')->selectRaw('lodgings.host_id, count(*) as total')->pluck('total', 'host_id');
        $decimals = DB::table('marketplace_countries')->pluck('currency_decimals', 'currency');
        ModerationLog::create(['moderatable_type' => User::class, 'moderatable_id' => $request->user()->id,
            'performed_by' => $request->user()->id, 'action' => 'booking_settlements_viewed', 'meta' => $data]);

        return response()->json($page->through(function (BookingSettlement $settlement) use ($accounts, $sent, $decimals): array {
            $booking = $settlement->booking;
            $hostId = $booking->lodging->host_id;
            $account = $accounts[$hostId] ?? null;

            return [
                ...$settlement->only(['public_id', 'currency', 'paid_minor', 'refund_minor', 'withheld_fee_minor', 'payout_minor', 'commission_minor',
                    'refund_status', 'refund_reference', 'payout_status', 'payout_reference', 'payout_due_at', 'problem', 'problem_reported_at', 'resolution']),
                'payout_due' => $settlement->payout_status === 'pending' && $settlement->payout_due_at->isPast(),
                'currency_decimals' => $decimals[$settlement->currency] ?? 0,
                'test' => $settlement->payment->provider !== FlutterwaveClient::LIVE,
                'transaction' => $settlement->payment->provider_reference,
                'booking' => ['public_id' => $booking->public_id, 'status' => $booking->status, 'cancelled_by' => $booking->cancelled_by,
                    'check_in' => $booking->check_in->toDateString(), 'check_out' => $booking->check_out->toDateString(),
                    'arrived_at' => $booking->arrived_at, 'lodging' => $booking->lodging->title,
                    'guest' => $booking->user?->name, 'host' => $booking->lodging->host?->name],
                'new_host' => (int) ($sent[$hostId] ?? 0) < config('bookings.new_host_payouts'),
                'account' => $account ? ['method' => $account->method, 'provider' => $account->provider, 'name' => $account->account_name,
                    'number' => $account->account_number, 'changed_at' => $account->updated_at] : null,
            ];
        }))->header('Cache-Control', 'private, no-store');
    }

    public function payout(Request $request, BookingSettlement $settlement): JsonResponse
    {
        $data = $this->sent($request);

        return $this->respond($this->settlements->recordPayout($settlement, $request->user(), $data['amount_minor'], $data['reference']));
    }

    public function refund(Request $request, BookingSettlement $settlement): JsonResponse
    {
        $data = $this->sent($request);

        return $this->respond($this->settlements->recordRefund($settlement, $request->user(), $data['amount_minor'], $data['reference']));
    }

    public function resolve(Request $request, BookingSettlement $settlement): JsonResponse
    {
        $data = $request->validate(['refund_percent' => 'required|integer|between:0,100', 'note' => 'required|string|max:500']);

        return $this->respond($this->settlements->resolve($settlement, $request->user(), (int) $data['refund_percent'], $data['note']));
    }

    /** @return array{amount_minor: int, reference: string} */
    private function sent(Request $request): array
    {
        $data = $request->validate(['amount_minor' => 'required|integer|min:1', 'reference' => 'required|string|max:120']);

        return ['amount_minor' => (int) $data['amount_minor'], 'reference' => trim($data['reference'])];
    }

    private function respond(BookingSettlement $settlement): JsonResponse
    {
        return response()->json(['data' => $settlement->only(['public_id', 'refund_status', 'payout_status', 'refund_minor', 'payout_minor'])]);
    }
}
