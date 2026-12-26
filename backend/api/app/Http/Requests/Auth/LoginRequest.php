<?php

namespace App\Http\Requests\Auth;

use Illuminate\Foundation\Http\FormRequest;

class LoginRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'identifier' => ['required', 'string', 'max:255'], // email or phone
            'password' => ['required', 'string'],
            'otp' => ['nullable', 'digits:6'], // administrators' second step
            'device_name' => ['nullable', 'string', 'max:120'],
        ];
    }
}
