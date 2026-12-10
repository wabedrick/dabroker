<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\ForgotPasswordRequest;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Requests\Auth\RegisterRequest;
use App\Http\Requests\Auth\ResetPasswordRequest;
use App\Http\Requests\Auth\ResendOtpRequest;
use App\Http\Requests\Auth\VerifyOtpRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Services\OtpService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;
use Spatie\Permission\Models\Role;

class AuthController extends Controller
{
    public function __construct(private readonly OtpService $otpService) {}

    public function register(RegisterRequest $request): JsonResponse
    {
        $requiresOtp = $this->otpEnabled();
        $data = $request->validated();
        $role = $data['preferred_role'] ?? 'buyer';

        $this->ensureDefaultRolesExist($role);

        $user = DB::transaction(function () use ($data, $requiresOtp, $role) {
            $user = User::create([
                'name' => $data['name'],
                'email' => $data['email'],
                'phone' => $data['phone'],
                'country_code' => $data['country_code'],
                'preferred_role' => $role,
                'password' => $data['password'],
                'status' => $requiresOtp ? 'pending' : 'active',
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

        if ($requiresOtp) {
            try {
                $this->otpService->send($this->verificationEmail($user), 'registration');
            } catch (\Throwable $e) {
                \Illuminate\Support\Facades\Log::error('Failed to send registration OTP', ['error_type' => $e::class]);
                return response()->json([
                    'message' => 'Registration successful, but we could not send the OTP. Please request a new one.',
                    'data' => new UserResource($user),
                ], 201);
            }
        }

        return response()->json([
            'message' => $requiresOtp
                ? 'Registration successful. Check your email for the verification code to activate your account.'
                : 'Registration successful.',
            'data' => new UserResource($user),
        ], 201);
    }

    public function resendOtp(ResendOtpRequest $request): JsonResponse
    {
        $data = $request->validated();

        $user = $this->findUserByIdentifier($data['identifier'], true);

        if (! $this->otpEnabled()) {
            return response()->json([
                'message' => 'OTP verification is currently disabled.',
            ]);
        }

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

    public function verifyOtp(VerifyOtpRequest $request): JsonResponse
    {
        $data = $request->validated();

        if (! $this->otpEnabled()) {
            return response()->json([
                'message' => 'OTP verification is disabled.',
            ]);
        }

        $user = $this->findUserByIdentifier($data['identifier']);

        if (! $this->otpService->verify($this->verificationEmail($user), $data['purpose'], $data['otp'])) {
            throw ValidationException::withMessages([
                'otp' => __('Invalid or expired OTP code.'),
            ]);
        }

        if ($data['purpose'] === 'registration' && $user->status === 'pending') {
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

    public function login(LoginRequest $request): JsonResponse
    {
        try {
            $user = User::query()
                ->where('email', $request->identifier)
                ->orWhere('phone', $request->identifier)
                ->first();

            if (! $user || ! Hash::check($request->password, $user->password)) {
                throw ValidationException::withMessages([
                    'identifier' => [__('auth.failed')],
                ]);
            }

            if ($this->otpEnabled() && $user->status === 'pending') {
                $email = $this->verificationEmail($user);
                try {
                    $this->otpService->send($email, 'registration');
                } catch (\Throwable $e) {
                    \Illuminate\Support\Facades\Log::error('Failed to send login OTP', ['error_type' => $e::class]);
                    throw ValidationException::withMessages([
                        'identifier' => 'OTP_VERIFICATION_REQUIRED',
                        'otp_error' => 'Failed to send OTP. Please try again later.',
                    ]);
                }
                throw ValidationException::withMessages([
                    'identifier' => 'OTP_VERIFICATION_REQUIRED',
                ]);
            }

            if (! $this->otpEnabled() && $user->status === 'pending') {
                $user->update(['status' => 'active']);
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

    private function otpEnabled(): bool
    {
        return (bool) config('otp.enabled', true);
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
}
