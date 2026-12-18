<?php

namespace App\Services\Push;

enum PushResult
{
    case Sent;
    /** The device token no longer works; stop using it. */
    case InvalidToken;
    /** Firebase refused this message; retrying won't help. */
    case Rejected;
}
