<?php

namespace App\Http\Middleware;

use App\Actions\Safety\GetPolicyStatusAction;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** People agree to the Terms and Community Guidelines before they post anything. */
class RequirePolicyAcceptance
{
    public function __construct(private readonly GetPolicyStatusAction $getPolicyStatusAction) {}

    public function handle(Request $request, Closure $next): Response
    {
        if ($request->isMethodSafe() || $request->isMethod('DELETE') || ! config('policies.enforce')) {
            return $next($request);
        }
        $status = ($this->getPolicyStatusAction)($request->user());
        if (! $status['accepted']) {
            return response()->json([
                'message' => 'Agree to the DaBroker Terms and Community Guidelines, then try again. If you do not see them, update the app.',
                'code' => 'policy_acceptance_required',
                'policies' => $status,
            ], 428);
        }

        return $next($request);
    }
}
