<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class MarzPaySandboxCheckout extends Model
{
    protected $table = 'marzpay_sandbox_checkouts';

    protected $guarded = ['id'];

    protected $hidden = ['phone_hash'];
}
