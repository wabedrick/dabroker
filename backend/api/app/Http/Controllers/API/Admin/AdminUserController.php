<?php

namespace App\Http\Controllers\API\Admin;

use App\Actions\User\ActivateUserAction;
use App\Actions\User\BanUserAction;
use App\Actions\User\PromoteToAdministratorAction;
use App\Actions\User\UpdateAccountByAdministratorAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\DeleteUserRequest;
use App\Http\Requests\Admin\UpdateUserRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Services\ModerationDeletionService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class AdminUserController extends Controller
{
    public function index(Request $request): AnonymousResourceCollection
    {
        $users = User::query()
            ->with(['roles', 'permissions', 'media'])
            ->withAvg('ratings as average_rating', 'rating')
            ->withCount('ratings')
            ->when($request->search, function ($query, $search) {
                $query->where('name', 'like', "%{$search}%")
                    ->orWhere('email', 'like', "%{$search}%");
            })
            ->when($request->role, function ($query, $role) {
                $query->role($role);
            })
            ->latest()
            ->paginate(20);

        return UserResource::collection($users);
    }

    public function show(User $user): UserResource
    {
        return new UserResource($user->load(['roles', 'permissions', 'properties']));
    }

    public function update(UpdateUserRequest $request, User $user, UpdateAccountByAdministratorAction $updateAccountByAdministratorAction): UserResource
    {
        $updateAccountByAdministratorAction($request->user(), $user, $request->validated());

        return new UserResource($user->fresh(['roles', 'permissions', 'properties']));
    }

    public function ban(Request $request, User $user, BanUserAction $banUserAction): UserResource
    {
        $banUserAction($request->user(), $user);

        return new UserResource($user->load(['roles', 'permissions']));
    }

    public function activate(Request $request, User $user, ActivateUserAction $activateUserAction): UserResource
    {
        $activateUserAction($request->user(), $user);

        return new UserResource($user->load(['roles', 'permissions']));
    }

    public function promote(Request $request, User $user, PromoteToAdministratorAction $promoteToAdministratorAction): UserResource
    {
        $promoteToAdministratorAction($request->user(), $user);

        return new UserResource($user->fresh(['roles', 'permissions']));
    }

    public function destroy(DeleteUserRequest $request, User $user, ModerationDeletionService $service): JsonResponse
    {
        $data = $request->validated();
        $case = $service->request($request->user(), 'user', (string) $user->id, $data['reason']);

        return response()->json(['message' => 'Deletion requested. A super admin must approve it.', 'data' => $case], 202);
    }
}
