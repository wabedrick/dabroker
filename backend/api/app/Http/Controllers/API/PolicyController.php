<?php

namespace App\Http\Controllers\API;

use App\Actions\Safety\AcceptPoliciesAction;
use App\Actions\Safety\GetPolicyStatusAction;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PolicyController extends Controller
{
    public function show(Request $request, GetPolicyStatusAction $getPolicyStatusAction): JsonResponse
    {
        return response()->json(['data' => $getPolicyStatusAction($request->user('sanctum'))]);
    }

    public function accept(Request $request, AcceptPoliciesAction $acceptPoliciesAction, GetPolicyStatusAction $getPolicyStatusAction): JsonResponse
    {
        $data = $request->validate(['version' => ['required', 'string', 'max:24']]);
        $acceptPoliciesAction($request->user(), $data['version']);

        return response()->json(['data' => $getPolicyStatusAction($request->user())]);
    }
}
