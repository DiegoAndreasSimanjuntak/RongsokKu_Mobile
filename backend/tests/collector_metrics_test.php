<?php
declare(strict_types=1);

require_once __DIR__ . '/../collector_metrics.php';

function assert_metric(string $name, mixed $actual, mixed $expected): void
{
    if (is_float($expected)) {
        if (!is_numeric($actual) || abs((float)$actual - $expected) > 0.001) {
            fwrite(STDERR, "FAIL {$name}: expected {$expected}, got " . var_export($actual, true) . PHP_EOL);
            exit(1);
        }
    } elseif ($actual !== $expected) {
        fwrite(STDERR, "FAIL {$name}: expected " . var_export($expected, true)
            . ', got ' . var_export($actual, true) . PHP_EOL);
        exit(1);
    }
    echo "PASS {$name}" . PHP_EOL;
}

$metrics = calculate_collector_metrics(
    [
        [
            'id' => 1,
            'pickup_date' => '2026-12-10',
            'time_slot' => '09.00–11.00',
            'picked_at' => '2026-12-10 11:00:00',
            'scheduled_at' => '2026-12-09 12:00:00',
            'status' => 'selesai',
            'cancelled_by' => null,
        ],
        [
            'id' => 2,
            'pickup_date' => '2026-12-10',
            'time_slot' => '09.00–11.00',
            'picked_at' => '2026-12-10 11:01:00',
            'scheduled_at' => '2026-12-09 12:00:00',
            'status' => 'ditimbang',
            'cancelled_by' => null,
        ],
        [
            'id' => 3,
            'pickup_date' => '2026-12-10',
            'time_slot' => '09.00–11.00',
            'picked_at' => null,
            'scheduled_at' => null,
            'status' => 'dibatalkan',
            'cancelled_by' => 'pengepul',
        ],
    ],
    [
        ['request_id' => 1, 'status' => 'selesai', 'resolution' => 'Pakai harga awal'],
        ['request_id' => 2, 'status' => 'selesai', 'resolution' => 'Kompromi'],
    ],
);

assert_metric('ketepatan waktu memakai batas akhir slot', $metrics['punctuality_rate'], 50.0);
assert_metric('tingkat penerimaan mengecualikan request yang ditolak', $metrics['acceptance_rate'], 66.67);
assert_metric('kepatuhan harga menghitung keputusan untuk warga', $metrics['price_compliance_rate'], 50.0);

$emptyMetrics = calculate_collector_metrics([], []);
assert_metric('metrik tanpa sampel bernilai null', $emptyMetrics['punctuality_rate'], null);
assert_metric('penerimaan tanpa sampel bernilai null', $emptyMetrics['acceptance_rate'], null);
assert_metric('kepatuhan tanpa sampel bernilai null', $emptyMetrics['price_compliance_rate'], null);
