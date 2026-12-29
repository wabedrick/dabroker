<?php

namespace App\Http\Controllers\API;

use App\Actions\Safety\BlockUserAction;
use App\Http\Controllers\Controller;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class UserBlockController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $blocks = UserBlock::query()->where('blocker_id', $request->user()->id)->with('blocked.media')->latest('id')->paginate(50);

        return response()->json($blocks->through(fn (UserBlock $block): array => [
            'user_id' => $block->blocked_id,
            'name' => $block->blocked?->name ?? 'Deleted user',
            'avatar' => $block->blocked?->getFirstMediaUrl('avatar') ?? '',
            'blocked_at' => $block->created_at?->toIso8601String(),
        ]));
    }

    public function store(Request $request, BlockUserAction $blockUserAction): JsonResponse
    {
        $data = $request->validate(['user_id' => ['required', 'integer']]);
        $blockUserAction($request->user(), User::findOrFail($data['user_id']));

        return response()->json(['message' => 'Blocked. You and this person can no longer contact each other.'], 201);
    }

    /** Unblocking someone who is not blocked is not an error. */
    public function destroy(Request $request, int $user): JsonResponse
    {
        UserBlock::query()->where('blocker_id', $request->user()->id)->where('blocked_id', $user)->delete();

        return response()->json(['message' => 'Unblocked.']);
    }
}
