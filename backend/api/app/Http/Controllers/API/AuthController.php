<?php

namespace App\Http\Controllers\API;

use App\Actions\User\AuthenticateUserAction;
use App\Actions\User\ConfirmAdministratorSignInAction;
use App\Actions\User\RegisterUserAction;
use App\Actions\User\ReplaceProfilePhotoAction;
use App\Actions\User\ResetPasswordAction;
use App\Actions\User\SendAccountCodeAction;
use App\Actions\User\SignOutDeviceAction;
use App\Actions\User\UpdateProfileAction;
use App\Actions\User\VerifyAccountCodeAction;
use App\Data\Registration;
use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\ForgotPasswordRequest;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Requests\Auth\RegisterRequest;
use App\Http\Requests\Auth\ResendVerificationEmailRequest;
use App\Http\Requests\Auth\ResetPasswordRequest;
use App\Http\Requests\Auth\UpdateProfileRequest;
use App\Http\Requests\Auth\UploadProfilePhotoRequest;
use App\Http\Requests\Auth\VerifyEmailRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Services\TrustedDevices;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;
use Laravel\Sanctum\PersonalAccessToken;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;

class AuthController extends Controller
{
    /** Browsers keep their trusted-device secret here, out of reach of page scripts. */
    private const TRUSTED_DEVICE_COOKIE = 'dabroker_trusted_device';

    public function register(RegisterRequest $request, RegisterUserAction $registerUserAction, SendAccountCodeAction $sendAccountCodeAction): JsonResponse
    {
        $user = $registerUserAction(Registration::fromValidated($request->validated()));

        return response()->json([
            'message' => $sendAccountCodeAction($user, 'registration')
                ? 'Registration successful. Check your email for the verification code to activate your account.'
                : 'Registration successful, but we could not send the OTP. Please request a new one.',
            'data' => new UserResource($user),
        ], 201);
    }

    public function resendVerificationEmail(ResendVerificationEmailRequest $request, SendAccountCodeAction $sendAccountCodeAction): JsonResponse
    {
        $data = $request->validated();
        $user = User::query()->identifiedBy($data['identifier'])->first()
            ?? throw ValidationException::withMessages(['identifier' => __('auth.failed')]);

        if (! $sendAccountCodeAction($user, $data['purpose'])) {
            return response()->json(['message' => 'Failed to send OTP. Please try again later.'], 500);
        }

        return response()->json(['message' => 'OTP resent successfully.']);
    }

    public function verifyEmail(VerifyEmailRequest $request, VerifyAccountCodeAction $verifyAccountCodeAction): JsonResponse
    {
        $data = $request->validated();
        $user = User::query()->identifiedBy($data['identifier'])->firstOrFail();
        $user = $verifyAccountCodeAction($user, $data['purpose'], $data['otp']);

        return response()->json([
            'message' => 'OTP verified successfully.',
            'data' => new UserResource($user->fresh()),
        ]);
    }

    public function login(
        LoginRequest $request,
        AuthenticateUserAction $authenticateUserAction,
        ConfirmAdministratorSignInAction $confirmAdministratorSignInAction,
        TrustedDevices $trustedDevices,
    ): JsonResponse {
        try {
            $code = $request->validated('otp');
            $trusted = $request->hasSession() ? $request->cookie(self::TRUSTED_DEVICE_COOKIE) : $request->validated('trusted_device_token');
            $user = $authenticateUserAction((string) $request->identifier, (string) $request->password, $code, is_string($trusted) ? $trusted : null);
            $newlyTrusted = $code !== null && $request->boolean('trust_device') && $trustedDevices->days() > 0
                && $confirmAdministratorSignInAction->appliesTo($user) ? $trustedDevices->trust($user) : null;

            $data = ['user' => new UserResource($user)];
            if ($request->hasSession()) {
                Auth::guard('web')->login($user);
                $request->session()->regenerate();
            } else {
                abort_if($request->header('X-Broker-Client') === 'web', 400, 'Browser session is unavailable.');
                $data['token'] = $user->createToken($request->device_name ?? 'auth_token')->plainTextToken;
            }
            $user->update(['last_login_at' => now()]);

            if ($newlyTrusted && ! $request->hasSession()) {
                $data['trusted_device_token'] = $newlyTrusted;
            }
            $response = response()->json(['message' => 'Login successful.', 'data' => $data]);

            return $newlyTrusted && $request->hasSession()
                ? $response->withCookie(cookie(self::TRUSTED_DEVICE_COOKIE, $newlyTrusted, $trustedDevices->days() * 1440,
                    '/api/v1/auth', secure: config('session.secure'), httpOnly: true, sameSite: 'strict'))
                : $response;
        } catch (ValidationException|HttpExceptionInterface $e) {
            throw $e;
        } catch (\Throwable $e) {
            // Database messages can quote the account's details, so only the kind of error is kept.
            Log::error('Login failed unexpectedly', ['error_type' => $e::class, 'at' => basename($e->getFile()).':'.$e->getLine()]);

            return response()->json([
                'message' => 'An unexpected error occurred during login. Please try again later.',
            ], 500);
        }
    }

    public function forgotPassword(ForgotPasswordRequest $request, SendAccountCodeAction $sendAccountCodeAction): JsonResponse
    {
        $user = User::query()->identifiedBy($request->validated()['identifier'])->firstOrFail();

        if (! $sendAccountCodeAction($user, 'password_reset')) {
            return response()->json(['message' => 'Failed to send OTP. Please try again later.'], 500);
        }

        return response()->json(['message' => 'Verification code sent to your account email.']);
    }

    public function resetPassword(ResetPasswordRequest $request, ResetPasswordAction $resetPasswordAction): JsonResponse
    {
        $data = $request->validated();
        $user = User::query()->identifiedBy($data['identifier'])->firstOrFail();
        $resetPasswordAction($user, $data['otp'], $data['password']);

        return response()->json(['message' => 'Password reset successful.']);
    }

    public function logout(Request $request, SignOutDeviceAction $signOutDeviceAction): JsonResponse
    {
        $token = $request->user()?->currentAccessToken();
        if ($token instanceof PersonalAccessToken) {
            $signOutDeviceAction($request->user(), $token);
        }
        if ($request->hasSession()) {
            Auth::guard('web')->logout();
            $request->session()->invalidate();
            $request->session()->regenerateToken();
        }

        return response()->json(['message' => 'Logged out successfully.']);
    }

    public function me(Request $request): UserResource
    {
        return new UserResource($request->user());
    }

    public function updateProfile(UpdateProfileRequest $request, UpdateProfileAction $updateProfileAction): JsonResponse
    {
        $user = $updateProfileAction($request->user(), $request->validated());

        return response()->json([
            'message' => 'Profile updated successfully.',
            'data' => new UserResource($user->fresh()),
        ]);
    }

    public function updatePhoto(UploadProfilePhotoRequest $request, ReplaceProfilePhotoAction $replaceProfilePhotoAction): JsonResponse
    {
        $user = $replaceProfilePhotoAction($request->user(), $request->file('file'));

        return response()->json([
            'message' => 'Profile photo updated.',
            'data' => new UserResource($user->fresh()),
        ]);
    }

    public function removePhoto(Request $request): JsonResponse
    {
        $request->user()->clearMediaCollection('avatar');

        return response()->json([
            'message' => 'Profile photo removed.',
            'data' => new UserResource($request->user()->fresh()),
        ]);
    }
}
