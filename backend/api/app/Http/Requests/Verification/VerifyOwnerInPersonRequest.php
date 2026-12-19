<?php

namespace App\Http\Requests\Verification;

use Illuminate\Foundation\Http\FormRequest;

class VerifyOwnerInPersonRequest extends FormRequest
{
    /** Only a super admin other than the owner may verify an owner in person. */
    public function authorize(): bool
    {
        abort_unless($this->user()->hasRole('super_admin'), 403, 'Only a super admin can verify an owner in person.');
        abort_if((int) $this->route('property')->owner_id === (int) $this->user()->id, 403, 'A separate super admin must verify your owner account.');

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'reason' => 'required|string|min:10|max:1000',
            'in_person_confirmed' => 'required|accepted',
        ];
    }
}
