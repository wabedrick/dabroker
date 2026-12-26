<?php

namespace Tests\Feature\Lodging;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\User;
use App\Services\BookingStatusService;
use Illuminate\Foundation\Testing\RefreshDatabaseState;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Tests\TestCase;

class MySqlBookingConcurrencyTest extends TestCase
{
    public function test_concurrent_approvals_cannot_confirm_the_last_room_twice(): void
    {
        if (DB::getDefaultConnection() !== 'mysql' || ! function_exists('pcntl_fork')) {
            $this->markTestSkipped('Requires MySQL and pcntl on the integration runner.');
        }

        $host = User::factory()->create();
        $guest = User::factory()->create();
        try {
            $lodging = Lodging::factory()->create([
                'host_id' => $host->id, 'total_rooms' => 1, 'is_available' => true,
            ]);
            $bookings = Booking::factory()->count(2)->create([
                'lodging_id' => $lodging->id, 'user_id' => $guest->id, 'status' => 'pending',
                'rooms_count' => 1, 'check_in' => now()->addDay(), 'check_out' => now()->addDays(2),
            ]);

            DB::disconnect();
            $children = [];
            $startAt = microtime(true) + 0.5;
            foreach ($bookings as $booking) {
                $pid = pcntl_fork();
                $this->assertGreaterThanOrEqual(0, $pid);
                if ($pid === 0) {
                    usleep((int) (max(0, $startAt - microtime(true)) * 1_000_000));
                    try {
                        app(BookingStatusService::class)->change($booking, 'confirmed', $host->id, hostDecision: true);
                        exit(0);
                    } catch (HttpExceptionInterface $error) {
                        exit($error->getStatusCode() === 409 ? 1 : 2);
                    }
                }
                $children[] = $pid;
            }

            $results = [];
            foreach ($children as $child) {
                pcntl_waitpid($child, $status);
                $this->assertTrue(pcntl_wifexited($status));
                $results[] = pcntl_wexitstatus($status);
            }
            $this->assertEqualsCanonicalizing([0, 1], $results);
            $this->assertSame(1, Booking::where('lodging_id', $lodging->id)->where('status', 'confirmed')->count());
        } finally {
            // Separate processes need committed rows, which no transaction rolls back.
            // Rebuild the schema before the next test so none of them leak into it.
            RefreshDatabaseState::$migrated = false;
        }
    }
}
