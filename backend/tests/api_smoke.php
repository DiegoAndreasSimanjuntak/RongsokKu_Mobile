<?php
declare(strict_types=1);

require_once __DIR__ . '/../config.php';

$apiUrl = $argv[1] ?? getenv('RONGSOKKU_API_URL') ?: 'http://127.0.0.1:8000/api.php';
$baseUrl = filter_var($apiUrl, FILTER_VALIDATE_URL);
if ($baseUrl === false) {
    fwrite(STDERR, "URL API tidak valid.\n");
    exit(2);
}
if (!extension_loaded('curl')) {
    fwrite(STDERR, "Ekstensi PHP curl wajib diaktifkan.\n");
    exit(2);
}

$pdo = database_connection();
$runId = strtoupper(bin2hex(random_bytes(4)));
$userEmail = "smoke-{$runId}@rongsokku.test";
$userPassword = 'SmokePass123!';
$materialName = "Material Smoke {$runId}";
$requestCodes = [
    "SMOKE-{$runId}-A",
    "SMOKE-{$runId}-B",
    "SMOKE-{$runId}-C",
    "SMOKE-{$runId}-D",
];
$topupCodes = [];
$temporaryUserId = null;
$temporaryCollectorUserId = null;
$temporaryCollectorId = null;
$temporaryMaterialId = null;
$temporaryProofFile = null;
$uploadedProofPath = null;
$demoDisputeSnapshot = null;
$passes = 0;
$failures = 0;

function api_request(
    string $method,
    string $resource,
    array $query = [],
    ?array $body = null,
    ?string $token = null,
    array $files = [],
): array {
    global $baseUrl;
    $query = ['resource' => $resource, ...$query];
    $url = $baseUrl . (str_contains($baseUrl, '?') ? '&' : '?') . http_build_query($query);
    $headers = ['Accept: application/json'];
    if ($body !== null && !$files) $headers[] = 'Content-Type: application/json; charset=utf-8';
    if ($token !== null && $token !== '') $headers[] = 'Authorization: Bearer ' . $token;

    $handle = curl_init($url);
    curl_setopt_array($handle, [
        CURLOPT_CUSTOMREQUEST => $method,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_TIMEOUT => 20,
    ]);
    if ($files) {
        $fields = $body ?? [];
        foreach ($files as $field => $path) {
            $fields[$field] = new CURLFile($path, 'image/png', basename($path));
        }
        curl_setopt($handle, CURLOPT_POSTFIELDS, $fields);
    } elseif ($body !== null) {
        curl_setopt($handle, CURLOPT_POSTFIELDS, json_encode($body));
    }
    $raw = curl_exec($handle);
    $status = (int)curl_getinfo($handle, CURLINFO_RESPONSE_CODE);
    $error = curl_error($handle);
    curl_close($handle);

    return [
        'status' => $status,
        'json' => is_string($raw) ? json_decode($raw, true) : null,
        'raw' => is_string($raw) ? $raw : '',
        'error' => $error,
    ];
}

function parallel_accept(int $requestId, array $tokens): array
{
    global $baseUrl;
    $multi = curl_multi_init();
    $handles = [];
    foreach ($tokens as $token) {
        $handle = curl_init(
            $baseUrl . '?' . http_build_query([
                'resource' => 'pickup_requests',
                'action' => 'accept',
                'id' => $requestId,
            ]),
        );
        curl_setopt_array($handle, [
            CURLOPT_POST => true,
            CURLOPT_POSTFIELDS => '{}',
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_HTTPHEADER => [
                'Accept: application/json',
                'Content-Type: application/json; charset=utf-8',
                'Authorization: Bearer ' . $token,
            ],
            CURLOPT_TIMEOUT => 20,
        ]);
        curl_multi_add_handle($multi, $handle);
        $handles[] = $handle;
    }

    do {
        $result = curl_multi_exec($multi, $running);
        if ($running) curl_multi_select($multi, 1.0);
    } while ($running && $result === CURLM_OK);

    $responses = [];
    foreach ($handles as $handle) {
        $raw = curl_multi_getcontent($handle);
        $responses[] = [
            'status' => (int)curl_getinfo($handle, CURLINFO_RESPONSE_CODE),
            'json' => is_string($raw) ? json_decode($raw, true) : null,
            'raw' => is_string($raw) ? $raw : '',
            'error' => curl_error($handle),
        ];
        curl_multi_remove_handle($multi, $handle);
        curl_close($handle);
    }
    curl_multi_close($multi);
    return $responses;
}

function check_case(string $label, bool $passed): void
{
    global $passes, $failures;
    if ($passed) {
        $passes++;
        echo "PASS: {$label}\n";
    } else {
        $failures++;
        echo "FAIL: {$label}\n";
    }
}

function check_status(string $label, array $response, int $status): void
{
    check_case(
        $label . " (HTTP {$status})",
        $response['status'] === $status
            && is_array($response['json'])
            && ($response['json']['success'] ?? false) === ($status < 400),
    );
}

function response_data(array $response): array
{
    $data = $response['json']['data'] ?? null;
    return is_array($data) ? $data : [];
}

function create_request_payload(string $code, int $materialId, ?int $collectorId, float $weight): array
{
    return [
        'code' => $code,
        'collector_id' => $collectorId,
        'pickup_date' => date('Y-m-d'),
        'time_slot' => '08.00-10.00',
        'address' => [
            'label' => 'Rumah',
            'detail' => 'Alamat sementara pengujian',
            'kelurahan' => 'Karawang Kulon',
            'kecamatan' => 'Karawang Barat',
            'patokan' => 'Data smoke test',
        ],
        'items' => [[
            'material_id' => $materialId,
            'weight_kg' => $weight,
            'price' => 1,
            'actual_kg' => 999,
        ]],
        'notes' => 'Permintaan sementara smoke test',
    ];
}

function cleanup_test_data(): void
{
    global $pdo, $requestCodes, $topupCodes, $temporaryUserId, $userEmail;
    global $temporaryCollectorUserId, $temporaryCollectorId, $temporaryProofFile, $uploadedProofPath;
    global $temporaryMaterialId, $materialName, $demoDisputeSnapshot;

    $codeMarks = implode(',', array_fill(0, count($requestCodes), '?'));
    $completed = $pdo->prepare(
        'SELECT pickup_requests.collector_id, COUNT(*) AS completed_count '
        . 'FROM pickup_requests JOIN transactions ON transactions.request_id = pickup_requests.id '
        . "WHERE pickup_requests.code IN ({$codeMarks}) GROUP BY pickup_requests.collector_id"
    );
    $completed->execute($requestCodes);
    foreach ($completed->fetchAll() as $row) {
        $restoreCount = $pdo->prepare(
            'UPDATE collectors SET transaction_count = GREATEST(transaction_count - ?, 0) WHERE id = ?'
        );
        $restoreCount->execute([(int)$row['completed_count'], (int)$row['collector_id']]);
    }

    foreach ($requestCodes as $code) {
        $find = $pdo->prepare('SELECT id FROM pickup_requests WHERE code = ?');
        $find->execute([$code]);
        $requestId = $find->fetchColumn();
        if ($requestId !== false) {
            $pdo->prepare('DELETE FROM disputes WHERE request_id = ?')->execute([$requestId]);
            $pdo->prepare('DELETE FROM transactions WHERE request_id = ?')->execute([$requestId]);
            $pdo->prepare('DELETE FROM pickup_requests WHERE id = ?')->execute([$requestId]);
        }
    }
    foreach ($topupCodes as $code) {
        $pdo->prepare('DELETE FROM topups WHERE code = ?')->execute([$code]);
    }
    if ($uploadedProofPath !== null) {
        $privateRoot = getenv('RONGSOKKU_PRIVATE_STORAGE')
            ?: dirname(dirname(dirname(__DIR__))) . DIRECTORY_SEPARATOR . 'rongsokku_private';
        $proofFile = rtrim($privateRoot, DIRECTORY_SEPARATOR)
            . DIRECTORY_SEPARATOR
            . str_replace('/', DIRECTORY_SEPARATOR, $uploadedProofPath);
        if (is_file($proofFile) && !unlink($proofFile)) {
            throw new RuntimeException('Bukti gambar sementara tidak dapat dibersihkan.');
        }
    }
    if ($temporaryProofFile !== null && is_file($temporaryProofFile)) {
        if (!unlink($temporaryProofFile)) {
            throw new RuntimeException('Berkas PNG sementara tidak dapat dibersihkan.');
        }
    }
    if ($temporaryCollectorId !== null) {
        $pdo->prepare('DELETE FROM collectors WHERE id = ?')->execute([$temporaryCollectorId]);
    }
    if ($temporaryCollectorUserId !== null) {
        $pdo->prepare('DELETE FROM users WHERE id = ?')->execute([$temporaryCollectorUserId]);
    }
    if ($temporaryUserId !== null) {
        $pdo->prepare('DELETE FROM users WHERE id = ?')->execute([$temporaryUserId]);
    }
    $pdo->prepare('DELETE FROM users WHERE email = ?')->execute([$userEmail]);
    if ($temporaryMaterialId !== null) {
        $pdo->prepare('DELETE FROM materials WHERE id = ?')->execute([$temporaryMaterialId]);
    } else {
        $pdo->prepare('DELETE FROM materials WHERE name = ?')->execute([$materialName]);
    }
    if ($demoDisputeSnapshot !== null) {
        $dispute = $demoDisputeSnapshot['dispute'];
        $request = $demoDisputeSnapshot['request'];
        $restoreDispute = $pdo->prepare(
            'UPDATE disputes SET status = ?, resolution = ?, penalty = ?, collector_note = ? WHERE id = ?'
        );
        $restoreDispute->execute([
            $dispute['status'],
            $dispute['resolution'],
            $dispute['penalty'],
            $dispute['collector_note'],
            $dispute['id'],
        ]);
        $restoreRequest = $pdo->prepare(
            'UPDATE pickup_requests SET status = ?, final_total = ? WHERE id = ?'
        );
        $restoreRequest->execute([
            $request['status'],
            $request['final_total'],
            $request['id'],
        ]);
    }
}

try {
    $credentials = [
        'warga' => ['demo.warga@rongsokku.test', 'Demo12345!'],
        'pengepul' => ['demo.pengepul@rongsokku.test', 'Demo12345!'],
        'pengepul2' => ['demo.pengepul2@rongsokku.test', 'Demo12345!'],
        'pengepul3' => ['demo.pengepul3@rongsokku.test', 'Demo12345!'],
        'admin' => ['demo.admin@rongsokku.test', 'Demo12345!'],
    ];
    $tokens = [];
    foreach ($credentials as $role => [$email, $password]) {
        $login = api_request('POST', 'auth', ['action' => 'login'], [
            'email' => $email,
            'password' => $password,
        ]);
        check_status("Login demo {$role}", $login, 200);
        $tokens[$role] = (string)(response_data($login)['session_token'] ?? '');
        if ($tokens[$role] === '') throw new RuntimeException("Token demo {$role} tidak diterima.");
    }

    $collectors = $pdo->query(
        "SELECT collectors.id, users.email FROM collectors "
        . "JOIN users ON users.id = collectors.user_id "
        . "WHERE users.email IN ('demo.pengepul@rongsokku.test', 'demo.pengepul2@rongsokku.test') "
        . 'ORDER BY users.email'
    )->fetchAll();
    $collectorIds = [];
    foreach ($collectors as $collector) $collectorIds[$collector['email']] = (int)$collector['id'];
    $primaryCollectorId = $collectorIds['demo.pengepul@rongsokku.test'] ?? 0;
    $secondCollectorId = $collectorIds['demo.pengepul2@rongsokku.test'] ?? 0;
    if ($primaryCollectorId < 1 || $secondCollectorId < 1) {
        throw new RuntimeException('Dua pengepul demo terverifikasi tidak ditemukan.');
    }

    foreach ([$primaryCollectorId, $secondCollectorId] as $collectorId) {
        $topupCode = "SMOKE-TOP-{$runId}-{$collectorId}";
        $pdo->prepare(
            "INSERT INTO topups (code, collector_id, amount, sender, status, note) "
            . "VALUES (?, ?, 10000000, 'Smoke test', 'disetujui', 'Data sementara smoke test')"
        )->execute([$topupCode, $collectorId]);
        $topupCodes[] = $topupCode;
    }

    $material = $pdo->query(
        "SELECT id, index_price FROM materials WHERE name = 'Kardus' LIMIT 1"
    )->fetch();
    if (!$material) throw new RuntimeException('Material Kardus tidak ditemukan.');
    $materialId = (int)$material['id'];
    $indexPrice = (int)$material['index_price'];

    $temporaryCollectorEmail = "smoke-collector-{$runId}@rongsokku.test";
    $temporaryCollectorPassword = 'SmokeCollector123!';
    $insertUser = $pdo->prepare(
        "INSERT INTO users (name, email, phone, role, status, password_hash) "
        . "VALUES ('Smoke Pengepul', ?, '080000000001', 'pengepul', 'active', ?)"
    );
    $insertUser->execute([
        $temporaryCollectorEmail,
        password_hash($temporaryCollectorPassword, PASSWORD_DEFAULT),
    ]);
    $temporaryCollectorUserId = (int)$pdo->lastInsertId();
    $insertCollector = $pdo->prepare(
        "INSERT INTO collectors (user_id, name, owner, accepted_categories, is_verified) "
        . "VALUES (?, 'Lapak Smoke', 'Smoke Pengepul', '[]', 1)"
    );
    $insertCollector->execute([$temporaryCollectorUserId]);
    $temporaryCollectorId = (int)$pdo->lastInsertId();
    $temporaryCollectorLogin = api_request('POST', 'auth', ['action' => 'login'], [
        'email' => $temporaryCollectorEmail,
        'password' => $temporaryCollectorPassword,
    ]);
    check_status('Login pengepul smoke baru', $temporaryCollectorLogin, 200);
    $temporaryCollectorToken = (string)(response_data($temporaryCollectorLogin)['session_token'] ?? '');
    if ($temporaryCollectorToken === '') {
        throw new RuntimeException('Token pengepul smoke tidak diterima.');
    }

    check_status(
        'Harga collector POST nol ditolak',
        api_request('POST', 'collector_prices', [], [
            'collector_id' => $temporaryCollectorId,
            'material_id' => $materialId,
            'price' => 0,
        ], $temporaryCollectorToken),
        422,
    );
    $temporaryPrice = api_request('POST', 'collector_prices', [], [
        'material_id' => $materialId,
        'price' => 700,
    ], $temporaryCollectorToken);
    check_status('Pengepul membuat harga beli positif', $temporaryPrice, 201);
    $temporaryPriceId = (int)(response_data($temporaryPrice)['id'] ?? 0);
    check_status(
        'Harga collector PUT nol ditolak',
        api_request('PUT', 'collector_prices', ['id' => $temporaryPriceId], [
            'price' => 0,
        ], $temporaryCollectorToken),
        422,
    );

    $deleteWithHistory = api_request(
        'DELETE',
        'collectors',
        ['id' => $primaryCollectorId],
        null,
        $tokens['pengepul'],
    );
    check_status('Lapak yang memiliki riwayat tidak dapat dihapus', $deleteWithHistory, 409);
    check_case(
        'Penolakan hapus lapak menyertakan alasan penutupan',
        ($deleteWithHistory['json']['message'] ?? '') ===
            'Lapak tidak bisa dihapus karena sudah punya permintaan atau top-up. Tutup lapak saja.',
    );
    $deletedCollectorId = $temporaryCollectorId;
    check_status(
        'Pemilik dapat menghapus lapak tanpa riwayat',
        api_request(
            'DELETE',
            'collectors',
            ['id' => $temporaryCollectorId],
            null,
            $temporaryCollectorToken,
        ),
        200,
    );
    $remainingPrices = $pdo->prepare('SELECT COUNT(*) FROM collector_prices WHERE collector_id = ?');
    $remainingPrices->execute([$deletedCollectorId]);
    check_case('Harga beli ikut terhapus melalui cascade', (int)$remainingPrices->fetchColumn() === 0);
    $temporaryCollectorId = null;
    $reloginWithoutCollector = api_request('POST', 'auth', ['action' => 'login'], [
        'email' => $temporaryCollectorEmail,
        'password' => $temporaryCollectorPassword,
    ]);
    check_status('Pengepul tetap dapat login setelah lapaknya dihapus', $reloginWithoutCollector, 200);
    $orphanCollectorToken = (string)(response_data($reloginWithoutCollector)['session_token'] ?? '');
    $orphanCollectorRequests = api_request(
        'GET',
        'pickup_requests',
        [],
        null,
        $orphanCollectorToken,
    );
    check_status('Akun tanpa lapak mendapat respons terkelola', $orphanCollectorRequests, 403);

    $proofCode = "SMOKE-PROOF-{$runId}";
    $topupCodes[] = $proofCode;
    $proofPayload = [
        'code' => $proofCode,
        'amount' => 50000,
        'sender' => 'Smoke test',
    ];
    $missingProof = api_request(
        'POST',
        'topups',
        [],
        $proofPayload,
        $tokens['pengepul'],
    );
    check_status('Top-up tanpa bukti ditolak', $missingProof, 422);
    check_case(
        'Top-up tanpa bukti memberikan pesan yang sesuai',
        ($missingProof['json']['message'] ?? '') === 'Bukti transfer wajib diunggah.',
    );
    $proofTempFile = tempnam(sys_get_temp_dir(), 'rsk-smoke-');
    $png = base64_decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/r3sAAAAASUVORK5CYII=',
        true,
    );
    if ($proofTempFile === false || $png === false) {
        throw new RuntimeException('Berkas PNG sementara tidak dapat dibuat.');
    }
    $temporaryProofFile = $proofTempFile;
    if (file_put_contents($temporaryProofFile, $png) === false) {
        throw new RuntimeException('Berkas PNG sementara tidak dapat dibuat.');
    }
    $topupWithProof = api_request(
        'POST',
        'topups',
        [],
        $proofPayload,
        $tokens['pengepul'],
        ['proof_image' => $temporaryProofFile],
    );
    check_status('Top-up dengan bukti PNG berhasil', $topupWithProof, 201);
    $uploadedProofPath = response_data($topupWithProof)['proof_image'] ?? null;
    check_case('Bukti top-up tersimpan sebagai gambar privat', is_string($uploadedProofPath) && $uploadedProofPath !== '');

    check_status('GET materials publik', api_request('GET', 'materials'), 200);
    check_status('GET statistik publik', api_request('GET', 'stats'), 200);
    check_status(
        'GET histori harga publik',
        api_request('GET', 'material_price_history', ['material_id' => $materialId, 'days' => 30]),
        200,
    );
    $publicCollectors = api_request('GET', 'collectors');
    check_status('GET pengepul publik', $publicCollectors, 200);
    $publicCollector = response_data($publicCollectors)[0] ?? [];
    check_case(
        'Data KTP/lapak privat tidak tampil untuk publik',
        !array_key_exists('ktp_image', $publicCollector)
            && !array_key_exists('shop_image', $publicCollector),
    );
    $collectorMetrics = api_request(
        'GET',
        'collectors',
        ['action' => 'metrics', 'id' => $primaryCollectorId],
    );
    check_status('GET metrik lapak publik', $collectorMetrics, 200);
    $metricsData = response_data($collectorMetrics);
    check_case(
        'Respons metrik berisi tiga ukuran rekam jejak',
        array_key_exists('punctuality_rate', $metricsData)
            && array_key_exists('acceptance_rate', $metricsData)
            && array_key_exists('price_compliance_rate', $metricsData),
    );
    $metricRates = [
        $metricsData['punctuality_rate'] ?? null,
        $metricsData['acceptance_rate'] ?? null,
        $metricsData['price_compliance_rate'] ?? null,
    ];
    check_case(
        'Nilai metrik berada di rentang persentase atau null',
        count($metricRates) === 3
            && array_reduce(
                $metricRates,
                static fn(bool $valid, mixed $rate): bool => $valid
                    && ($rate === null || (is_numeric($rate) && $rate >= 0 && $rate <= 100)),
                true,
            ),
    );

    foreach (['users', 'addresses', 'pickup_requests', 'transactions', 'topups', 'disputes'] as $resource) {
        check_status(
            "GET {$resource} ditolak tanpa token",
            api_request('GET', $resource),
            401,
        );
    }
    check_status(
        'POST materials ditolak tanpa token',
        api_request('POST', 'materials', [], ['name' => 'Smoke']),
        401,
    );
    check_status(
        'PUT materials ditolak tanpa token',
        api_request('PUT', 'materials', ['id' => $materialId], ['name' => 'Smoke']),
        401,
    );
    check_status(
        'DELETE materials ditolak tanpa token',
        api_request('DELETE', 'materials', ['id' => $materialId]),
        401,
    );
    check_status(
        'POST pickup ditolak tanpa token',
        api_request('POST', 'pickup_requests', [], []),
        401,
    );

    check_status(
        'Warga tidak dapat membuat material',
        api_request('POST', 'materials', [], ['name' => 'Tidak boleh'], $tokens['warga']),
        403,
    );
    check_status(
        'Warga tidak dapat mengubah material',
        api_request('PUT', 'materials', ['id' => $materialId], ['index_price' => $indexPrice], $tokens['warga']),
        403,
    );
    check_status(
        'Warga tidak dapat menghapus material',
        api_request('DELETE', 'materials', ['id' => $materialId], null, $tokens['warga']),
        403,
    );
    check_status(
        'Pengepul tidak dapat mengubah is_verified',
        api_request(
            'PUT',
            'collectors',
            ['id' => $primaryCollectorId],
            ['is_verified' => false],
            $tokens['pengepul'],
        ),
        403,
    );
    $pendingTopupId = (int)$pdo->query(
        "SELECT id FROM topups WHERE status = 'menunggu' ORDER BY id LIMIT 1"
    )->fetchColumn();
    check_status(
        'Pengepul tidak dapat mengubah status top-up',
        api_request(
            'PUT',
            'topups',
            ['id' => $pendingTopupId],
            ['status' => 'disetujui'],
            $tokens['pengepul'],
        ),
        403,
    );
    check_status(
        'Penolakan top-up admin wajib menyertakan catatan',
        api_request(
            'PUT',
            'topups',
            ['id' => $pendingTopupId],
            ['status' => 'ditolak'],
            $tokens['admin'],
        ),
        422,
    );

    $testMaterial = api_request('POST', 'materials', [], [
        'name' => $materialName,
        'category' => 'Smoke',
        'emoji' => 'R',
        'price_min' => 100,
        'index_price' => 200,
        'price_max' => 300,
    ], $tokens['admin']);
    check_status('Admin dapat membuat material dengan histori harga', $testMaterial, 201);
    $temporaryMaterialId = (int)(response_data($testMaterial)['id'] ?? 0);
    $initialHistory = api_request(
        'GET',
        'material_price_history',
        ['material_id' => $temporaryMaterialId],
    );
    check_case(
        'Material baru mencatat histori harga awal',
        count(response_data($initialHistory)) === 1,
    );
    check_status(
        'Admin dapat mengubah harga indeks',
        api_request(
            'PUT',
            'materials',
            ['id' => $temporaryMaterialId],
            ['index_price' => 210],
            $tokens['admin'],
        ),
        200,
    );
    $changedHistory = api_request(
        'GET',
        'material_price_history',
        ['material_id' => $temporaryMaterialId],
    );
    check_case(
        'Perubahan index_price menambah histori',
        count(response_data($changedHistory)) === 2,
    );
    check_status(
        'Harga material di luar rentang ditolak',
        api_request(
            'PUT',
            'materials',
            ['id' => $temporaryMaterialId],
            ['index_price' => 50],
            $tokens['admin'],
        ),
        422,
    );
    check_status(
        'Admin dapat menghapus data material uji',
        api_request('DELETE', 'materials', ['id' => $temporaryMaterialId], null, $tokens['admin']),
        200,
    );
    $temporaryMaterialId = null;

    $registration = api_request('POST', 'users', [], [
        'name' => 'Smoke Warga',
        'email' => $userEmail,
        'phone' => '080000000000',
        'password' => $userPassword,
        'role' => 'admin',
        'status' => 'active',
    ]);
    check_status('Registrasi publik memaksa role warga', $registration, 201);
    $temporaryUser = response_data($registration);
    $temporaryUserId = (int)($temporaryUser['id'] ?? 0);
    $testToken = (string)($temporaryUser['session_token'] ?? '');
    check_case('Akun hasil registrasi berperan warga', ($temporaryUser['role'] ?? '') === 'warga');
    if ($temporaryUserId < 1 || $testToken === '') {
        throw new RuntimeException('Akun uji tidak lengkap.');
    }
    check_status(
        'Warga dapat membaca akunnya sendiri',
        api_request('GET', 'users', ['id' => $temporaryUserId], null, $testToken),
        200,
    );
    check_status(
        'Ganti kata sandi dengan sandi lama keliru ditolak',
        api_request('PUT', 'users', ['id' => $temporaryUserId], [
            'old_password' => 'WrongOldPass!',
            'password' => 'SmokeNewPass123!',
        ], $testToken),
        422,
    );
    check_status(
        'Kata sandi baru di bawah delapan karakter ditolak',
        api_request('PUT', 'users', ['id' => $temporaryUserId], [
            'old_password' => $userPassword,
            'password' => 'short',
        ], $testToken),
        422,
    );
    $userPassword = 'SmokeNewPass123!';
    check_status(
        'Pemilik dapat mengganti kata sandi dengan sandi lama',
        api_request('PUT', 'users', ['id' => $temporaryUserId], [
            'old_password' => 'SmokePass123!',
            'password' => $userPassword,
        ], $testToken),
        200,
    );
    check_status(
        'Kata sandi baru dapat dipakai untuk login',
        api_request('POST', 'auth', ['action' => 'login'], [
            'email' => $userEmail,
            'password' => $userPassword,
        ]),
        200,
    );
    check_status(
        'Warga tidak dapat membaca akun lain',
        api_request('GET', 'users', ['id' => $temporaryUserId], null, $tokens['warga']),
        403,
    );

    $address = [
        'user_id' => 999999,
        'label' => 'Rumah',
        'detail' => 'Alamat smoke test',
        'kelurahan' => 'Karawang Kulon',
        'kecamatan' => 'Karawang Barat',
        'patokan' => 'Uji',
        'is_primary' => true,
    ];
    $firstAddress = api_request('POST', 'addresses', [], $address, $testToken);
    check_status('Alamat baru mengambil user_id dari sesi', $firstAddress, 201);
    $firstAddressId = (int)(response_data($firstAddress)['id'] ?? 0);
    check_case(
        'Alamat terhubung ke pemilik sesi',
        (int)(response_data($firstAddress)['user_id'] ?? 0) === $temporaryUserId,
    );
    check_status(
        'Warga lain tidak dapat membaca alamat',
        api_request('GET', 'addresses', ['id' => $firstAddressId], null, $tokens['warga']),
        403,
    );
    $secondAddress = api_request('POST', 'addresses', [], [
        ...$address,
        'is_primary' => false,
    ], $testToken);
    check_status('Alamat kedua berhasil dibuat', $secondAddress, 201);
    $secondAddressId = (int)(response_data($secondAddress)['id'] ?? 0);
    check_status(
        'Alamat utama tidak dapat dihapus bila ada alamat lain',
        api_request('DELETE', 'addresses', ['id' => $firstAddressId], null, $testToken),
        422,
    );
    check_status(
        'Alamat utama dapat dipindahkan secara atomik',
        api_request('PUT', 'addresses', ['id' => $secondAddressId], ['is_primary' => true], $testToken),
        200,
    );
    check_status(
        'Alamat utama lama dapat dihapus sesudah dipindahkan',
        api_request('DELETE', 'addresses', ['id' => $firstAddressId], null, $testToken),
        200,
    );
    check_status(
        'Satu-satunya alamat utama boleh dihapus',
        api_request('DELETE', 'addresses', ['id' => $secondAddressId], null, $testToken),
        200,
    );

    $underweight = api_request(
        'POST',
        'pickup_requests',
        [],
        create_request_payload($requestCodes[0], $materialId, null, 0.5),
        $testToken,
    );
    check_status('Berat estimasi total di bawah 1 kg ditolak', $underweight, 422);

    $openRequest = api_request(
        'POST',
        'pickup_requests',
        [],
        create_request_payload($requestCodes[0], $materialId, null, 1),
        $testToken,
    );
    check_status('Warga membuat permintaan terbuka', $openRequest, 201);
    $openData = response_data($openRequest);
    $openRequestId = (int)($openData['id'] ?? 0);
    $itemPrice = (int)($openData['items'][0]['price'] ?? 0);
    check_case(
        'Harga dari klien diabaikan dan index_price dipakai',
        $itemPrice === $indexPrice
            && array_key_exists('actual_kg', $openData['items'][0] ?? [])
            && $openData['items'][0]['actual_kg'] === null,
    );
    $openList = api_request(
        'GET',
        'pickup_requests',
        ['open' => '1'],
        null,
        $tokens['pengepul2'],
    );
    check_status('Pengepul kedua dapat melihat permintaan terbuka', $openList, 200);
    $openRows = response_data($openList);
    check_case(
        'Nomor warga tidak dibagikan pada daftar permintaan terbuka',
        !isset($openRows[0]['user_phone']),
    );
    check_status(
        'Warga lain tidak dapat membaca permintaan ini',
        api_request('GET', 'pickup_requests', ['id' => $openRequestId], null, $tokens['warga']),
        403,
    );
    check_status(
        'Warga tidak dapat mengubah status lewat PUT',
        api_request(
            'PUT',
            'pickup_requests',
            ['id' => $openRequestId],
            ['status' => 'selesai'],
            $testToken,
        ),
        409,
    );

    $raceResponses = parallel_accept($openRequestId, [$tokens['pengepul'], $tokens['pengepul2']]);
    $raceStatuses = array_column($raceResponses, 'status');
    sort($raceStatuses);
    check_case(
        'Klaim bersamaan menghasilkan tepat satu pemenang dan satu HTTP 409',
        $raceStatuses === [200, 409],
    );
    $claimed = $pdo->prepare('SELECT collector_id, status FROM pickup_requests WHERE id = ?');
    $claimed->execute([$openRequestId]);
    $claimedRow = $claimed->fetch();
    check_case(
        'Permintaan terbuka hanya terikat ke satu pengepul',
        $claimedRow
            && in_array((int)$claimedRow['collector_id'], [$primaryCollectorId, $secondCollectorId], true)
            && $claimedRow['status'] === 'dijadwalkan',
    );
    check_status(
        'Warga dapat membatalkan permintaan yang sudah dijadwalkan',
        api_request(
            'POST',
            'pickup_requests',
            ['action' => 'cancel', 'id' => $openRequestId],
            ['reason' => 'Pembersihan smoke test'],
            $testToken,
        ),
        200,
    );

    $assignedRequest = api_request(
        'POST',
        'pickup_requests',
        [],
        create_request_payload($requestCodes[1], $materialId, $primaryCollectorId, 1),
        $testToken,
    );
    check_status('Warga membuat permintaan untuk pengepul', $assignedRequest, 201);
    $assignedData = response_data($assignedRequest);
    $assignedId = (int)($assignedData['id'] ?? 0);
    check_case(
        'Nomor warga tersedia pada permintaan yang ditujukan ke pengepul',
        trim((string)($assignedData['user_phone'] ?? '')) !== '',
    );
    $wrongPickup = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'pickup', 'id' => $assignedId],
        [],
        $tokens['pengepul'],
    );
    check_status('Pickup sebelum accept ditolak sebagai konflik', $wrongPickup, 409);
    $accepted = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'accept', 'id' => $assignedId],
        [],
        $tokens['pengepul'],
    );
    check_status('Accept permintaan dengan deposit cukup', $accepted, 200);
    check_case(
        'Accept mencatat waktu jadwal',
        (response_data($accepted)['scheduled_at'] ?? null) !== null,
    );
    $picked = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'pickup', 'id' => $assignedId],
        [],
        $tokens['pengepul'],
    );
    check_status('Pickup mengubah status', $picked, 200);
    check_case('Pickup mencatat waktu penjemputan', (response_data($picked)['picked_at'] ?? null) !== null);
    check_status(
        'Berat aktual seluruhnya nol ditolak',
        api_request(
            'POST',
            'pickup_requests',
            ['action' => 'weigh', 'id' => $assignedId],
            ['items' => [['material_id' => $materialId, 'actual_kg' => 0]]],
            $tokens['pengepul'],
        ),
        422,
    );
    $weighed = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'weigh', 'id' => $assignedId],
        ['items' => [['material_id' => $materialId, 'actual_kg' => 0.75]]],
        $tokens['pengepul'],
    );
    check_status(
        'Weigh menyimpan berat aktual yang dikirim pengepul',
        $weighed,
        200,
    );
    check_case(
        'Weigh menyimpan actual_kg dan waktu timbang',
        (response_data($weighed)['items'][0]['actual_kg'] ?? null) == 0.75
            && (response_data($weighed)['weighed_at'] ?? null) !== null,
    );
    $transactionCount = $pdo->prepare('SELECT COUNT(*) FROM transactions WHERE request_id = ?');
    $confirmResponse = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'confirm', 'id' => $assignedId],
        [],
        $testToken,
    );
    check_case(
        'Konfirmasi timbang menyelesaikan status dan membuat transaksi',
        $confirmResponse['status'] === 200
            && (function () use ($transactionCount, $assignedId): bool {
                $transactionCount->execute([$assignedId]);
                return (int)$transactionCount->fetchColumn() === 1;
            })(),
    );
    check_case(
        'Konfirmasi mencatat waktu selesai',
        (response_data($confirmResponse)['completed_at'] ?? null) !== null,
    );
    check_status(
        'Konfirmasi ulang idempoten',
        api_request(
            'POST',
            'pickup_requests',
            ['action' => 'confirm', 'id' => $assignedId],
            [],
            $testToken,
        ),
        200,
    );
    $transactionCount->execute([$assignedId]);
    check_case('Konfirmasi ulang tidak menggandakan transaksi', (int)$transactionCount->fetchColumn() === 1);

    $disputable = api_request(
        'POST',
        'pickup_requests',
        [],
        create_request_payload($requestCodes[3], $materialId, $primaryCollectorId, 1),
        $testToken,
    );
    check_status('Warga membuat permintaan untuk uji sengketa', $disputable, 201);
    $disputableId = (int)(response_data($disputable)['id'] ?? 0);
    foreach (['accept', 'pickup'] as $transition) {
        check_status(
            "Aksi {$transition} permintaan uji sengketa",
            api_request(
                'POST',
                'pickup_requests',
                ['action' => $transition, 'id' => $disputableId],
                [],
                $tokens['pengepul'],
            ),
            200,
        );
    }
    $disputeWeigh = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'weigh', 'id' => $disputableId],
        ['items' => [['material_id' => $materialId, 'actual_kg' => 1]]],
        $tokens['pengepul'],
    );
    check_status('Timbang permintaan uji sengketa', $disputeWeigh, 200);
    $disputeInitialTotal = (int)(response_data($disputeWeigh)['final_total'] ?? 0);
    check_status(
        'Warga mengajukan sengketa melalui aksi khusus',
        api_request(
            'POST',
            'pickup_requests',
            ['action' => 'dispute', 'id' => $disputableId],
            ['complaint' => 'Hasil timbang perlu ditinjau.'],
            $testToken,
        ),
        201,
    );
    $requestDisputes = api_request(
        'GET',
        'disputes',
        ['request_id' => $disputableId],
        null,
        $testToken,
    );
    check_status('GET sengketa difilter untuk permintaan warga', $requestDisputes, 200);
    $createdDisputes = response_data($requestDisputes);
    check_case('Sengketa yang dibuat terlihat oleh pemilik', count($createdDisputes) === 1);
    $createdDisputeId = (int)($createdDisputes[0]['id'] ?? 0);
    $resolvedTotal = max(0, $disputeInitialTotal - 500);
    $resolved = api_request(
        'POST',
        'disputes',
        ['action' => 'resolve', 'id' => $createdDisputeId],
        ['resolution' => 'Kompromi', 'resolved_total' => $resolvedTotal],
        $tokens['admin'],
    );
    check_status('Admin menetapkan total hasil sengketa', $resolved, 200);
    $confirmedDispute = api_request(
        'POST',
        'pickup_requests',
        ['action' => 'confirm', 'id' => $disputableId],
        [],
        $testToken,
    );
    check_status('Warga mengonfirmasi hasil sengketa', $confirmedDispute, 200);
    $transactionAfterDispute = $pdo->prepare(
        'SELECT final_total, commission FROM transactions WHERE request_id = ?'
    );
    $transactionAfterDispute->execute([$disputableId]);
    $resolvedTransaction = $transactionAfterDispute->fetch();
    check_case(
        'Transaksi memakai resolved_total dan komisi 5%',
        $resolvedTransaction
            && (int)$resolvedTransaction['final_total'] === $resolvedTotal
            && (int)$resolvedTransaction['commission'] === (int)round($resolvedTotal * 0.05),
    );

    $noDepositRequest = api_request(
        'POST',
        'pickup_requests',
        [],
        create_request_payload($requestCodes[2], $materialId, null, 1),
        $testToken,
    );
    check_status('Permintaan terbuka kedua untuk uji saldo berhasil dibuat', $noDepositRequest, 201);
    $noDepositId = (int)(response_data($noDepositRequest)['id'] ?? 0);
    $thirdCollector = (int)$pdo->query(
        "SELECT id FROM collectors WHERE user_id = "
        . "(SELECT id FROM users WHERE email = 'demo.pengepul3@rongsokku.test') LIMIT 1"
    )->fetchColumn();
    $assignThird = $pdo->prepare('UPDATE pickup_requests SET collector_id = ? WHERE id = ?');
    $assignThird->execute([$thirdCollector, $noDepositId]);
    check_status(
        'Pengepul dengan saldo di bawah Rp 50.000 ditolak',
        api_request(
            'POST',
            'pickup_requests',
            ['action' => 'accept', 'id' => $noDepositId],
            [],
            $tokens['pengepul3'],
        ),
        409,
    );


    $disputeRow = $pdo->query(
        "SELECT disputes.id, disputes.status, disputes.resolution, disputes.penalty, "
        . "disputes.collector_note, pickup_requests.id AS request_id, "
        . "pickup_requests.status AS request_status, pickup_requests.final_total "
        . "FROM disputes JOIN pickup_requests ON pickup_requests.id = disputes.request_id "
        . "WHERE disputes.code = 'DEMO-SKT-001' LIMIT 1"
    )->fetch();
    if ($disputeRow) {
        $demoDisputeSnapshot = [
            'dispute' => [
                'id' => (int)$disputeRow['id'],
                'status' => $disputeRow['status'],
                'resolution' => $disputeRow['resolution'],
                'penalty' => $disputeRow['penalty'],
                'collector_note' => $disputeRow['collector_note'],
            ],
            'request' => [
                'id' => (int)$disputeRow['request_id'],
                'status' => $disputeRow['request_status'],
                'final_total' => $disputeRow['final_total'],
            ],
        ];
        $pdo->prepare("UPDATE disputes SET status = 'menunggu' WHERE id = ?")->execute([$disputeRow['id']]);
        $pdo->prepare(
            "UPDATE pickup_requests SET status = 'ditimbang' WHERE id = ?"
        )->execute([$disputeRow['request_id']]);
        check_status(
            'Pengepul tidak dapat memutuskan sengketa',
            api_request(
                'POST',
                'disputes',
                ['action' => 'resolve', 'id' => (int)$disputeRow['id']],
                ['resolution' => 'Uji'],
                $tokens['pengepul'],
            ),
            403,
        );
        check_status(
            'Admin dapat memutuskan DEMO-SKT-001',
            api_request(
                'POST',
                'disputes',
                ['action' => 'resolve', 'id' => (int)$disputeRow['id']],
                ['resolution' => 'Keputusan smoke test', 'resolved_total' => 1000],
                $tokens['admin'],
            ),
            200,
        );
    } else {
        check_case('DEMO-SKT-001 tersedia untuk uji resolusi', false);
    }

    $deactivate = api_request(
        'POST',
        'users',
        ['action' => 'deactivate', 'id' => $temporaryUserId],
        ['password' => $userPassword],
        $testToken,
    );
    check_status('Pemilik dapat menonaktifkan akun dengan kata sandi', $deactivate, 200);
    $inactiveLogin = api_request('POST', 'auth', ['action' => 'login'], [
        'email' => $userEmail,
        'password' => $userPassword,
    ]);
    check_status('Login akun inactive ditolak', $inactiveLogin, 401);
    check_case(
        'Login inactive menjelaskan bahwa akun dinonaktifkan',
        ($inactiveLogin['json']['message'] ?? '') === 'Akun ini sudah dinonaktifkan.',
    );
    check_status(
        'Logout mencabut sesi pengepul',
        api_request('POST', 'auth', ['action' => 'logout'], [], $tokens['pengepul3']),
        200,
    );
    check_status(
        'Token setelah logout ditolak',
        api_request('GET', 'topups', [], null, $tokens['pengepul3']),
        401,
    );
} catch (Throwable $error) {
    $failures++;
    fwrite(STDERR, 'FAIL: Persiapan/eksekusi smoke test: ' . $error->getMessage() . "\n");
} finally {
    try {
        cleanup_test_data();
    } catch (Throwable $cleanupError) {
        $failures++;
        fwrite(STDERR, 'FAIL: Pembersihan data smoke test: ' . $cleanupError->getMessage() . "\n");
    }
}

echo "\nHasil: {$passes} PASS, {$failures} FAIL\n";
exit($failures === 0 ? 0 : 1);
