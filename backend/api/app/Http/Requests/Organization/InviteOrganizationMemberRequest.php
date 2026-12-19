<?php

namespace App\Http\Requests\Organization;

use App\Models\PropertyOrganization;
use Illuminate\Foundation\Http\FormRequest;

class InviteOrganizationMemberRequest extends FormRequest
{
    private ?PropertyOrganization $organization = null;

    /** Only the organization's representative may invite; anyone else gets a 404. */
    public function authorize(): bool
    {
        $this->organization();

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'user_id' => 'required|integer|exists:users,id',
        ];
    }

    public function organization(): PropertyOrganization
    {
        return $this->organization ??= PropertyOrganization::query()->where('public_id', $this->route('id'))
            ->where('representative_id', $this->user()->id)->firstOrFail();
    }
}
