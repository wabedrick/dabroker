<?php

namespace App\Http\Requests\Lodging;

use Illuminate\Foundation\Http\FormRequest;

class ReorderLodgingPhotosRequest extends FormRequest
{
    /** Only the lodging's host may reorder its photos. */
    public function authorize(): bool
    {
        abort_unless($this->route('lodging')->host_id === $this->user()->id, 403);

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'ids' => ['present', 'array', 'list'], 'ids.*' => ['required', 'uuid', 'distinct'],
        ];
    }
}
