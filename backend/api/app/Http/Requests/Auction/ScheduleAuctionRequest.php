<?php

namespace App\Http\Requests\Auction;

use Illuminate\Foundation\Http\FormRequest;

class ScheduleAuctionRequest extends FormRequest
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
            'property_id' => 'required|exists:properties,public_id',
            'start_time' => 'required|date|after:now',
            'end_time' => 'required|date|after:start_time',
            'starting_price' => 'required|numeric|min:0|max:9999999999999.99|decimal:0,2',
            'reserve_price' => 'nullable|numeric|gte:starting_price|max:9999999999999.99|decimal:0,2',
        ];
    }
}
