<?php

namespace App\Http\Requests\Lodging;

use App\Models\Lodging;
use Illuminate\Foundation\Http\FormRequest;

class LodgingAvailabilityRequest extends FormRequest
{
    /** Hosts and staff can always see availability; anyone else only for a live, bookable lodging. Others get a 404. */
    public function authorize(): bool
    {
        $lodging = $this->route('lodging');
        $user = $this->user('sanctum');
        $staff = $user && ($user->hasRole('admin') || $user->hasRole('super_admin'));
        abort_unless(($user && (int) $user->id === (int) $lodging->host_id) || $staff
            || ($lodging->status === 'approved' && $lodging->is_available && ! in_array($lodging->type, Lodging::PROPERTY_ONLY_TYPES, true)), 404);

        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'check_in' => 'required|date',
            'check_out' => 'required|date|after:check_in',
            'lodging_room_id' => 'nullable|uuid',
        ];
    }
}
