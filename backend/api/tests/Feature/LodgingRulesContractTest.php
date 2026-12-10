<?php

namespace Tests\Feature;

use App\Models\Lodging;
use Illuminate\Foundation\Testing\RefreshDatabase;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class LodgingRulesContractTest extends TestCase
{
    use RefreshDatabase;

    public static function ruleFormats(): array
    {
        return [
            'legacy boolean flags' => [['no_smoking' => true, 'no_pets' => false], ['No smoking']],
            'enabled flags' => [['no_smoking' => true, 'no_pets' => true], ['No smoking', 'No pets']],
            'text list' => [['No smoking', 'Check in after 14:00'], ['No smoking', 'Check in after 14:00']],
            'named text' => [['arrival' => ' Check in after 14:00 '], ['Check in after 14:00']],
            'empty' => [[], []],
            'disabled flags' => [['no_smoking' => false], []],
            'absent' => [null, null],
        ];
    }

    #[DataProvider('ruleFormats')]
    public function test_public_list_and_detail_return_list_rules_without_changing_storage(?array $stored, ?array $expected): void
    {
        $lodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true, 'rules' => $stored]);
        $this->getJson('/api/v1/lodgings')->assertOk()->assertJsonPath('data.0.rules', $expected);
        $this->getJson('/api/v1/lodgings/'.$lodging->public_id)->assertOk()->assertJsonPath('data.rules', $expected);
        $this->assertSame($stored, $lodging->fresh()->rules);
    }
}
