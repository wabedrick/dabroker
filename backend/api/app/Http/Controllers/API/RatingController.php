<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Rating\ListRatingsRequest;
use App\Http\Requests\Rating\StoreRatingRequest;
use App\Http\Resources\RatingResource;
use App\Models\Lodging;
use App\Models\User;
use App\Services\UserBlocks;
use Illuminate\Support\Facades\Auth;

class RatingController extends Controller
{
    public function index(ListRatingsRequest $request, UserBlocks $userBlocks)
    {

        if ($request->rateable_type === 'user') {
            $model = User::findOrFail($request->rateable_id);
        } else {
            $model = Lodging::where('public_id', $request->rateable_id)->firstOrFail();
        }

        $reviews = $model->ratings()
            ->with('user.media')
            ->tap(fn ($query) => $userBlocks->hideFrom($request->user('sanctum'), $query, 'ratings.user_id'))
            ->latest()
            ->paginate(10);

        return RatingResource::collection($reviews);
    }

    public function store(StoreRatingRequest $request, UserBlocks $userBlocks)
    {

        if ($request->rateable_type === 'user') {
            $model = User::findOrFail($request->rateable_id);
        } else {
            $model = Lodging::where('public_id', $request->rateable_id)->firstOrFail();
        }
        $user = Auth::user();
        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }
        $ownRecord = $model instanceof User
            ? (int) $model->id === (int) $user->id
            : (int) $model->host_id === (int) $user->id;
        abort_if($ownRecord, 403, 'You cannot rate yourself or your own listing.');
        $userBlocks->assertCanInteract($user->id, $model instanceof User ? $model->id : $model->host_id);

        $rating = $model->ratings()->updateOrCreate(
            ['user_id' => $user->id],
            [
                'rating' => $request->rating,
                'review' => $request->review,
            ]
        );

        return response()->json([
            'message' => 'Rating submitted successfully.',
            'data' => $rating,
        ]);
    }
}
