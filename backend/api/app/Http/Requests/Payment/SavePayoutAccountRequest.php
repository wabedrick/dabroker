<?php

namespace App\Http\Requests\Payment;

use App\Models\Lodging;
use Illuminate\Foundation\Http\FormRequest;

class SavePayoutAccountRequest extends FormRequest
{
    public function authorize(): bool
    {
        return Lodging::withTrashed()->where('host_id', $this->user()->id)->exists();
    }

    protected function prepareForValidation(): void
    {
        if (is_string($this->account_number)) {
            $this->merge(['account_number' => preg_replace('/[\s-]+/', '', $this->account_number)]);
        }
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'method' => 'required|in:mobile_money,bank',
            'provider' => 'required|string|max:80',
            'account_name' => 'required|string|max:120',
            'account_number' => ['required', 'string', $this->input('method') === 'mobile_money' ? 'regex:/^\+?\d{9,15}$/' : 'regex:/^[A-Za-z0-9]{6,34}$/'],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return ['account_number.regex' => 'Enter a valid account or phone number.'];
    }
}
