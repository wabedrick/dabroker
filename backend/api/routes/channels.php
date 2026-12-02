<?php

use Illuminate\Support\Facades\Broadcast;

Broadcast::channel('auctions.{auctionId}', function ($user, $auctionId) {
    return true; // Public channel, anyone can listen
});

Broadcast::channel('auctions', function ($user) {
    return true; // Public channel for list updates
});

Broadcast::channel('users.{id}', function ($user, $id) {
    return (int) $user->id === (int) $id;
});

Broadcast::channel('App.Models.User.{id}', function ($user, $id) {
    return (int) $user->id === (int) $id;
});
