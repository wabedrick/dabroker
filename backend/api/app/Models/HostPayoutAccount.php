<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** Where a host wants to be paid. The name and number are encrypted in the database. */
class HostPayoutAccount extends Model
{
    protected $fillable = ['user_id', 'method', 'provider', 'account_name', 'account_number'];

    protected $hidden = ['account_name', 'account_number'];

    protected $casts = ['account_name' => 'encrypted', 'account_number' => 'encrypted'];

    public function maskedNumber(): string
    {
        return '•••• '.substr($this->account_number, -4);
    }
}
