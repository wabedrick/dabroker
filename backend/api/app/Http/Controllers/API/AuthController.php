<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\ForgotPasswordRequest;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Requests\Auth\RegisterRequest;
use App\Http\Requests\Auth\ResetPasswordRequest;
use App\Http\Requests\Auth\ResendVerificationEmailRequest;
use App\Http\Requests\Auth\VerifyEmailRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Services\OtpService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\ValidationException;
use Spatie\Permission\Models\Role;

class AuthController extends Controller
{
    public function __construct(private readonly OtpService $otpService) {}

    public function register(RegisterRequest $request): JsonResponse
    {
        $data = $request->validated();
        $role = $data['preferred_role'] ?? 'buyer';

        $this->ensureDefaultRolesExist($role);

        $user = DB::transaction(function () use ($data, $role) {
            $user = User::create([
                'name' => $data['name'],
                'email' => $data['email'],
                'phone' => $data['phone'] ?? null,
                'country_code' => $data['country_code'] ?? null,
                'preferred_role' => $role,
                'password' => $data['password'],
                'status' => 'pending',
                'bio' => $data['bio'] ?? null,
                'metadata' => $data['metadata'] ?? null,
            ]);

            $user->assignRole('buyer');
            if ($role !== 'buyer') {
                $user->assignRole($role);
            }

            return $user;
        });

        $user->loadMissing(['roles.permissions', 'media']);

        try {
            $this->otpService->send($this->verificationEmail($user), 'registration');
        } catch (\Throwable $e) {
            \Illuminate\Support\Facades\Log::error('Failed to send registration OTP', ['error_type' => $e::class]);
            return response()->json([
                'message' => 'Registration successful, but we could not send the OTP. Please request a new one.',
                'data' => new UserResource($user),
            ], 201);
        }

        return response()->json([
            'message' => 'Registration successful. Check your email for the verification code to activate your account.',
            'data' => new UserResource($user),
        ], 201);
    }

    public function resendVerificationEmail(ResendVerificationEmailRequest $request): JsonResponse
    {
        $data = $request->validated();

        $user = $this->findUserByIdentifier($data['identifier'], true);

        $email = $this->verificationEmail($user);
        try {
            $this->otpService->send($email, $data['purpose']);
        } catch (\Throwable $e) {
            \Illuminate\Support\Facades\Log::error('Failed to resend OTP', ['error_type' => $e::class]);
            return response()->json([
                'message' => 'Failed to send OTP. Please try again later.',
            ], 500);
        }

        return response()->json([
            'message' => 'OTP resent successfully.',
        ]);
    }

    public function verifyEmail(VerifyEmailRequest $request): JsonResponse
    {
        $data = $request->validated();

        $user = $this->findUserByIdentifier($data['identifier']);

        if (! $this->otpService->verify($this->verificationEmail($user), $data['purpose'], $data['otp'])) {
            throw ValidationException::withMessages([
                'otp' => __('Invalid or expired OTP code.'),
            ]);
        }

        if ($data['purpose'] === 'registration' && in_array($user->status, ['pending', 'active'], true)) {
            $user->update([
                'status' => 'active',
                'email_verified_at' => now(),
            ]);
        }

        return response()->json([
            'message' => 'OTP verified successfully.',
            'data' => new UserResource($user->fresh()),
        ]);
    }

    /** Failed sign-ins allowed per account in LOGIN_LOCK_SECONDS, from any address. */
    private const LOGIN_MAX_FAILURES = 10;

    private const LOGIN_LOCK_SECONDS = 900;

    public function login(LoginRequest $request): JsonResponse
    {
        try {
            // The route limit is per address; this one is per account, so a
            // password-guessing botnet spread over many addresses is still capped.
            $limiterKey = 'login:'.hash('sha256', mb_strtolower(trim((string) $request->identifier)));
            if (RateLimiter::tooManyAttempts($limiterKey, self::LOGIN_MAX_FAILURES)) {
                throw ValidationException::withMessages([
                    'identifier' => [__('auth.throttle', ['seconds' => RateLimiter::availableIn($limiterKey)])],
                ])->status(429);
            }

            $user = User::query()
                ->where('email', $request->identifier)
                ->orWhere('phone', $request->identifier)
                ->first();

            // Hash even when the account doesn't exist, so response time doesn't reveal which accounts exist.
            $passwordMatches = Hash::check($request->password, $user?->password ?? self::dummyHash());
            if (! $user || ! $passwordMatches) {
                RateLimiter::hit($limiterKey, self::LOGIN_LOCK_SECONDS);
                throw ValidationException::withMessages([
                    'identifier' => [__('auth.failed')],
                ]);
            }
            RateLimiter::clear($limiterKey);

            if ($user->status === 'pending' || ($user->status === 'active' && ! $user->email_verified_at)) {
                // Login must not wait for SMTP or replace a code the user already has.
                // The verification screen sends new codes through the rate-limited resend endpoint.
                $this->verificationEmail($user);
                throw ValidationException::withMessages([
                    'identifier' => 'OTP_VERIFICATION_REQUIRED',
                ]);
            }

            if ($user->status !== 'active') {
                throw ValidationException::withMessages(['identifier' => [__('auth.failed')]]);
            }

            $data = ['user' => new UserResource($user)];
            if ($request->hasSession()) {
                \Illuminate\Support\Facades\Auth::guard('web')->login($user);
                $request->session()->regenerate();
            } else {
                abort_if($request->header('X-Broker-Client') === 'web', 400, 'Browser session is unavailable.');
                $data['token'] = $user->createToken($request->device_name ?? 'auth_token')->plainTextToken;
            }

            $user->update(['last_login_at' => now()]);

            return response()->json(['message' => 'Login successful.', 'data' => $data]);
        } catch (ValidationException|\Symfony\Component\HttpKernel\Exception\HttpExceptionInterface $e) {
            throw $e;
        } catch (\Throwable $e) {
            \Illuminate\Support\Facades\Log::error('Login error: ' . $e->getMessage(), ['exception' => $e]);
            return response()->json([
                'message' => 'An unexpected error occurred during login. Please try again later.',
            ], 500);
        }
    }

    public function forgotPassword(ForgotPasswordRequest $request): JsonResponse
    {
        $identifier = $request->validated()['identifier'];

        $user = User::query()
            ->where('email', $identifier)
            ->orWhere('phone', $identifier)
            ->firstOrFail();

        $email = $this->verificationEmail($user);
        try {
            $this->otpService->send($email, 'password_reset');
        } catch (\Throwable $e) {
            \Illuminate\Support\Facades\Log::error('Failed to send forgot password OTP', ['error_type' => $e::class]);
            return response()->json([
                'message' => 'Failed to send OTP. Please try again later.',
            ], 500);
        }

        return response()->json([
            'message' => 'Verification code sent to your account email.',
        ]);
    }

    public function resetPassword(ResetPasswordRequest $request): JsonResponse
    {
        $data = $request->validated();

        $user = $this->findUserByIdentifier($data['identifier']);

        if (! $this->otpService->verify($this->verificationEmail($user), 'password_reset', $data['otp'])) {
            throw ValidationException::withMessages([
                'otp' => __('Invalid or expired OTP code.'),
            ]);
        }

        $user->forceFill([
            'password' => $data['password'],
            'status' => $user->status === 'pending' ? 'active' : $user->status,
            'email_verified_at' => $user->email_verified_at ?? now(),
        ])->save();

        $user->tokens()->delete();

        return response()->json([
            'message' => 'Password reset successful.',
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $token = $request->user()?->currentAccessToken();
        if ($token instanceof \Laravel\Sanctum\PersonalAccessToken) {
            $token->delete();
            // A signed-out phone must not keep receiving this account's pushes.
            $request->user()->forceFill(['device_token' => null])->save();
        }
        if ($request->hasSession()) {
            \Illuminate\Support\Facades\Auth::guard('web')->logout();
            $request->session()->invalidate();
            $request->session()->regenerateToken();
        }

        return response()->json([
            'message' => 'Logged out successfully.',
        ]);
    }

    public function me(Request $request): UserResource
    {
        return new UserResource($request->user());
    }

    public function updateProfile(\App\Http\Requests\Auth\UpdateProfileRequest $request): JsonResponse
    {
        $user = DB::transaction(function () use ($request) {
            $user = User::whereKey($request->user()->id)->lockForUpdate()->firstOrFail();
            $user->update($request->validated());
            return $user;
        });

        return response()->json([
            'message' => 'Profile updated successfully.',
            'data' => new UserResource($user->fresh()),
        ]);
    }

    private function ensureDefaultRolesExist(string $requestedRole): void
    {
        $guard = (string) config('auth.defaults.guard', 'web');
        $requiredRoles = array_values(array_unique(['buyer', $requestedRole]));

        $existingCount = Role::query()
            ->where('guard_name', $guard)
            ->whereIn('name', $requiredRoles)
            ->count();

        if ($existingCount < count($requiredRoles)) {
            app(BasePermissionsSeeder::class)->run();
        }
    }

    private function verificationEmail(User $user): string
    {
        if (! $user->email) {
            throw ValidationException::withMessages([
                'identifier' => 'This account has no email address. Please contact support to add one before verification.',
            ]);
        }

        return $user->email;
    }

    private function findUserByIdentifier(string $identifier, bool $failWithValidationError = false): User
    {
        $user = User::query()
            ->where('email', $identifier)
            ->orWhere('phone', $identifier)
            ->first();

        if (! $user) {
            if ($failWithValidationError) {
                throw ValidationException::withMessages([
                    'identifier' => __('auth.failed'),
                ]);
            }

            throw (new ModelNotFoundException())->setModel(User::class);
        }

        return $user;
    }

    private static function dummyHash(): string
    {
        static $hash = null;

        return $hash ??= Hash::make('dabroker-timing-placeholder');
    }
}
