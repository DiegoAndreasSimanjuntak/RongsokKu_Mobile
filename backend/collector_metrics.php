<?php
declare(strict_types=1);

function collector_pickup_deadline(string $pickupDate, string $timeSlot): ?DateTimeImmutable
{
    if (preg_match('/(\d{1,2})[.:](\d{2})\s*$/u', trim($timeSlot), $match) !== 1) {
        return null;
    }
    $hour = (int)$match[1];
    $minute = (int)$match[2];
    if ($hour > 23 || $minute > 59) return null;

    $deadline = DateTimeImmutable::createFromFormat(
        '!Y-m-d H:i:s',
        $pickupDate . ' ' . sprintf('%02d:%02d:00', $hour, $minute),
    );
    $errors = DateTimeImmutable::getLastErrors();
    if (!$deadline || ($errors !== false && ($errors['warning_count'] || $errors['error_count']))) {
        return null;
    }
    return $deadline;
}

function calculate_collector_metrics(array $requests, array $disputes): array
{
    $pickedSamples = 0;
    $onTimePickups = 0;
    $scheduledRequests = 0;
    $collectorCancellations = 0;
    $eligibleRequestIds = [];

    foreach ($requests as $request) {
        if (!empty($request['scheduled_at'])) $scheduledRequests++;
        if (($request['status'] ?? '') === 'dibatalkan'
            && ($request['cancelled_by'] ?? '') === 'pengepul') {
            $collectorCancellations++;
        }

        $requestId = (int)($request['id'] ?? 0);
        if (in_array($request['status'] ?? '', ['ditimbang', 'selesai'], true)
            && $requestId > 0) {
            $eligibleRequestIds[$requestId] = true;
        }

        $pickedAt = trim((string)($request['picked_at'] ?? ''));
        if ($pickedAt === '') continue;
        $pickedSamples++;
        $deadline = collector_pickup_deadline(
            (string)($request['pickup_date'] ?? ''),
            (string)($request['time_slot'] ?? ''),
        );
        if ($deadline === null) continue;
        $pickedTime = DateTimeImmutable::createFromFormat('!Y-m-d H:i:s', $pickedAt);
        $errors = DateTimeImmutable::getLastErrors();
        if (!$pickedTime || ($errors !== false && ($errors['warning_count'] || $errors['error_count']))) {
            continue;
        }
        if ($pickedTime <= $deadline) $onTimePickups++;
    }

    $winningDisputes = 0;
    foreach ($disputes as $dispute) {
        $requestId = (int)($dispute['request_id'] ?? 0);
        if (isset($eligibleRequestIds[$requestId])
            && ($dispute['status'] ?? '') === 'selesai'
            && trim((string)($dispute['resolution'] ?? '')) === 'Pakai harga awal') {
            $winningDisputes++;
        }
    }

    $acceptanceSamples = $scheduledRequests + $collectorCancellations;
    $complianceSamples = count($eligibleRequestIds);
    return [
        'punctuality_rate' => $pickedSamples > 0
            ? round($onTimePickups / $pickedSamples * 100, 2)
            : null,
        'acceptance_rate' => $acceptanceSamples > 0
            ? round($scheduledRequests / $acceptanceSamples * 100, 2)
            : null,
        'price_compliance_rate' => $complianceSamples > 0
            ? round(max(0, 1 - $winningDisputes / $complianceSamples) * 100, 2)
            : null,
    ];
}
