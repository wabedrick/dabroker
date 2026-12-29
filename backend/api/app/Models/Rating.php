<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class Rating extends Model
{
    protected $fillable = [
        'user_id',
        'rateable_id',
        'rateable_type',
        'rating',
        'review',
    ];

    public function user()
    {
        return $this->belongsTo(User::class)->withTrashed();
    }

    public function rateable()
    {
        return $this->morphTo();
    }
}
