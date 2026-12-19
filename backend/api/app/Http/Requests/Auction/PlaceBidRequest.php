<?php

namespace App\Http\Requests\Auction;

use App\Exceptions\AuctionException;
use Illuminate\Foundation\Http\FormRequest;

class PlaceBidRequest extends FormRequest
{
    /** A seller is told they cannot bid on their own auction before the amount is checked. */
    public function authorize(): bool
    {
        throw_if($this->route('auction')->seller_id === $this->user()->id, AuctionException::ownAuction());

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'amount' => 'required|numeric|min:0|max:9999999999999.99|decimal:0,2',
        ];
    }
}
