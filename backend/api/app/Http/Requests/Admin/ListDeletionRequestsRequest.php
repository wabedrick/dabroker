<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;

class ListDeletionRequestsRequest extends FormRequest
{
    /** Only administrators may list deletion requests. */
    public function authorize(): bool
    {
        abort_unless($this->user()->hasAnyRole(['admin', 'super_admin']), 403);

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'status' => 'sometimes|in:pending,approved,rejected,all',
        ];
    }
}
