<?php

namespace App\Http\Requests\Marketplace;

use Illuminate\Foundation\Http\FormRequest;

class SaveCountryRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'name' => 'required|string|max:120', 'currency' => 'required|regex:/^[A-Z]{3}$/',
            'currency_symbol' => 'required|string|max:12', 'currency_decimals' => 'required|integer|min:0|max:4',
            'active' => 'required|boolean',
        ];
    }
}
