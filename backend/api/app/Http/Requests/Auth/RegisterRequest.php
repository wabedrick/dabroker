<?php

namespace App\Http\Requests\Auth;

use App\Rules\MaxJsonSize;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class RegisterRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * Get the validation rules that apply to the request.
     *
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email:rfc', 'max:255', 'unique:users,email'],
            'phone' => ['nullable', 'string', 'regex:/^\+?[0-9]{7,15}$/', 'unique:users,phone'],
            'country_code' => ['nullable', 'string', 'max:8'],
            'password' => ['required', 'string', 'min:10', 'confirmed'],
            'preferred_role' => ['nullable', 'in:buyer,seller,host,professional'],
            'bio' => ['nullable', 'string', 'max:500'],
            'metadata' => ['nullable', 'array', new MaxJsonSize],
            // Older apps do not send this; those people agree before they first post.
            'accepted_policy_version' => ['nullable', 'string', Rule::in([config('policies.version')])],
        ];
    }
}
