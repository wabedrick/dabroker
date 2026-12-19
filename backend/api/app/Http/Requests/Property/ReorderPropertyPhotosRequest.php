<?php

namespace App\Http\Requests\Property;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Facades\Gate;

class ReorderPropertyPhotosRequest extends FormRequest
{
    /** Only someone allowed to edit the property may change it. */
    public function authorize(): bool
    {
        Gate::authorize('update', $this->route('property'));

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
