<?php
declare(strict_types=1);

require_once __DIR__ . '/config.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

function respond(int $status, array $body): never
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$resources = [
    'users' => [
        'table' => 'users',
        'fields' => ['name', 'email', 'phone', 'role', 'status', 'password'],
        'filters' => ['id', 'email', 'role', 'status'],
        'json' => [],
    ],
    'addresses' => [
        'table' => 'addresses',
        'fields' => ['user_id', 'label', 'detail', 'kelurahan', 'kecamatan', 'patokan', 'is_primary'],
        'filters' => ['id', 'user_id'],
        'json' => [],
    ],
    'materials' => [
        'table' => 'materials',
        'fields' => ['name', 'category', 'emoji', 'price_min', 'price_max', 'index_price'],
        'filters' => ['id', 'category'],
        'json' => [],
    ],
    'collectors' => [
        'table' => 'collectors',
        'fields' => ['user_id', 'name', 'owner', 'phone', 'address', 'district', 'open_time', 'close_time', 'accepted_categories', 'distance_km', 'rating', 'transaction_count', 'is_open', 'is_verified', 'review_note'],
        'filters' => ['id', 'user_id', 'district', 'is_open', 'is_verified'],
        'json' => ['accepted_categories'],
    ],
    'collector_prices' => [
        'table' => 'collector_prices',
        'fields' => ['collector_id', 'material_id', 'price'],
        'filters' => ['id', 'collector_id', 'material_id'],
        'json' => [],
    ],
    'pickup_requests' => [
        'table' => 'pickup_requests',
        'fields' => ['code', 'user_id', 'collector_id', 'status', 'pickup_date', 'time_slot', 'address', 'notes', 'cancel_reason', 'items', 'estimated_weight', 'estimated_total', 'final_weight', 'final_total'],
        'filters' => ['id', 'code', 'user_id', 'collector_id', 'status'],
        'json' => ['address', 'items'],
    ],
    'transactions' => [
        'table' => 'transactions',
        'fields' => ['request_id', 'status', 'final_weight', 'final_total', 'commission', 'details'],
        'filters' => ['id', 'request_id', 'status'],
        'json' => ['details'],
    ],
    'topups' => [
        'table' => 'topups',
        'fields' => ['code', 'collector_id', 'amount', 'sender', 'status', 'note', 'proof_image'],
        'filters' => ['id', 'code', 'collector_id', 'status'],
        'json' => [],
    ],
    'disputes' => [
        'table' => 'disputes',
        'fields' => ['code', 'request_id', 'complaint', 'collector_note', 'resolution', 'penalty', 'status'],
        'filters' => ['id', 'code', 'request_id', 'status'],
        'json' => [],
    ],
];

function read_body(): array
{
    $body = json_decode(file_get_contents('php://input'), true);
    if (!is_array($body)) {
        respond(400, ['success' => false, 'message' => 'Body JSON tidak valid.']);
    }
    return $body;
}

function public_user(array $row): array
{
    unset($row['password_hash']);
    return $row;
}

function decode_json_fields(array $row, array $jsonFields): array
{
    foreach ($jsonFields as $field) {
        if (isset($row[$field]) && is_string($row[$field])) {
            $row[$field] = json_decode($row[$field], true);
        }
    }
    return $row;
}

function database_value(array $definition, string $field, mixed $value): mixed
{
    if (in_array($field, $definition['json'], true)) {
        return json_encode($value, JSON_UNESCAPED_UNICODE);
    }
    return is_bool($value) ? (int)$value : $value;
}

try {
    $pdo = database_connection();
    $method = $_SERVER['REQUEST_METHOD'];
    $resource = $_GET['resource'] ?? '';

    if ($resource === 'auth' && $method === 'POST' && ($_GET['action'] ?? '') === 'login') {
        $body = read_body();
        $statement = $pdo->prepare(
            'SELECT * FROM users WHERE email = :email AND status = :status LIMIT 1'
        );
        $statement->execute([
            'email' => trim((string)($body['email'] ?? '')),
            'status' => 'active',
        ]);
        $user = $statement->fetch();
        if (!$user || !password_verify((string)($body['password'] ?? ''), $user['password_hash'])) {
            respond(401, ['success' => false, 'message' => 'Email atau kata sandi salah.']);
        }
        respond(200, ['success' => true, 'data' => public_user($user)]);
    }

    if (!isset($resources[$resource])) {
        respond(404, ['success' => false, 'message' => 'Resource tidak dikenal.']);
    }

    $definition = $resources[$resource];
    $table = $definition['table'];
    $id = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);

    if ($method === 'GET') {
        $where = [];
        $values = [];
        foreach ($definition['filters'] as $field) {
            if (isset($_GET[$field])) {
                $where[] = "`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
        $columns = match ($resource) {
            'pickup_requests' => 'pickup_requests.*, '
                . '(SELECT name FROM collectors WHERE id = pickup_requests.collector_id) AS collector_name, '
                . '(SELECT name FROM users WHERE id = pickup_requests.user_id) AS user_name',
            'topups' => 'topups.*, '
                . '(SELECT name FROM collectors WHERE id = topups.collector_id) AS collector_name',
            'collectors' => 'collectors.*, '
                . '(SELECT email FROM users WHERE id = collectors.user_id) AS user_email',
            default => '*',
        };
        $sql = "SELECT {$columns} FROM `{$table}`"
            . ($where ? ' WHERE ' . implode(' AND ', $where) : '')
            . ' ORDER BY id DESC';
        $statement = $pdo->prepare($sql);
        $statement->execute($values);
        $rows = $statement->fetchAll();
        foreach ($rows as &$row) {
            $row = decode_json_fields($row, $definition['json']);
            if ($resource === 'users') $row = public_user($row);
        }
        unset($row);
        respond(200, ['success' => true, 'data' => $id ? ($rows[0] ?? null) : $rows]);
    }

    if ($method === 'POST') {
        $body = read_body();
        $columns = [];
        $values = [];
        foreach ($definition['fields'] as $field) {
            if (!array_key_exists($field, $body)) continue;
            if ($resource === 'users' && $field === 'password') {
                if (strlen((string)$body[$field]) < 8) {
                    respond(422, ['success' => false, 'message' => 'Kata sandi minimal 8 karakter.']);
                }
                $columns[] = 'password_hash';
                $values[] = password_hash((string)$body[$field], PASSWORD_DEFAULT);
                continue;
            }
            $columns[] = $field;
            $values[] = database_value($definition, $field, $body[$field]);
        }
        if (!$columns) respond(422, ['success' => false, 'message' => 'Tidak ada field untuk disimpan.']);
        $names = implode(', ', array_map(static fn($field) => "`{$field}`", $columns));
        $marks = implode(', ', array_fill(0, count($columns), '?'));
        $statement = $pdo->prepare("INSERT INTO `{$table}` ({$names}) VALUES ({$marks})");
        $statement->execute($values);
        $newId = (int)$pdo->lastInsertId();
        $select = $pdo->prepare("SELECT * FROM `{$table}` WHERE id = ?");
        $select->execute([$newId]);
        $row = $select->fetch();
        $row = decode_json_fields($row, $definition['json']);
        if ($resource === 'users') $row = public_user($row);
        respond(201, ['success' => true, 'data' => $row]);
    }

    if ($method === 'PUT') {
        if (!$id) respond(400, ['success' => false, 'message' => 'ID wajib diisi.']);
        $body = read_body();
        $resolveDispute = $resource === 'disputes'
            && ($body['resolve_dispute'] ?? false) === true;
        $applyResolvedTotal = $resolveDispute
            && array_key_exists('resolved_total', $body);
        if ($resolveDispute) {
            if ($applyResolvedTotal) {
                $resolvedTotal = filter_var($body['resolved_total'], FILTER_VALIDATE_INT);
                if ($resolvedTotal === false || $resolvedTotal < 0) {
                    respond(422, ['success' => false, 'message' => 'Total penyelesaian tidak valid.']);
                }
            }

            $pdo->beginTransaction();
            $disputeQuery = $pdo->prepare(
                'SELECT request_id, status FROM disputes WHERE id = ? FOR UPDATE'
            );
            $disputeQuery->execute([$id]);
            $lockedDispute = $disputeQuery->fetch();
            if (!$lockedDispute) {
                respond(404, ['success' => false, 'message' => 'Sengketa tidak ditemukan.']);
            }
            if ($lockedDispute['status'] !== 'menunggu') {
                respond(409, ['success' => false, 'message' => 'Sengketa sudah diputuskan.']);
            }

            $requestQuery = $pdo->prepare(
                'SELECT status FROM pickup_requests WHERE id = ? FOR UPDATE'
            );
            $requestQuery->execute([$lockedDispute['request_id']]);
            $lockedRequest = $requestQuery->fetch();
            if (!$lockedRequest || $lockedRequest['status'] !== 'ditimbang') {
                if ($applyResolvedTotal) {
                    respond(409, [
                        'success' => false,
                        'message' => 'Permintaan tidak lagi menunggu konfirmasi hasil timbang.',
                    ]);
                }
            } elseif ($applyResolvedTotal) {
                $updateTotal = $pdo->prepare(
                    'UPDATE pickup_requests SET final_total = ? WHERE id = ?'
                );
                $updateTotal->execute([$resolvedTotal, $lockedDispute['request_id']]);
            }
        }
        $sets = [];
        $values = [];
        foreach ($definition['fields'] as $field) {
            if (!array_key_exists($field, $body)) continue;
            if ($resource === 'users' && $field === 'password') {
                if ($body[$field] === '') continue;
                $sets[] = '`password_hash` = ?';
                $values[] = password_hash((string)$body[$field], PASSWORD_DEFAULT);
                continue;
            }
            $sets[] = "`{$field}` = ?";
            $values[] = database_value($definition, $field, $body[$field]);
        }
        if (!$sets) respond(422, ['success' => false, 'message' => 'Tidak ada field untuk diperbarui.']);
        $values[] = $id;
        $statement = $pdo->prepare("UPDATE `{$table}` SET " . implode(', ', $sets) . ' WHERE id = ?');
        $statement->execute($values);
        $select = $pdo->prepare("SELECT * FROM `{$table}` WHERE id = ?");
        $select->execute([$id]);
        $row = $select->fetch();
        if (!$row) respond(404, ['success' => false, 'message' => 'Data tidak ditemukan.']);
        $row = decode_json_fields($row, $definition['json']);
        if ($resource === 'users') $row = public_user($row);
        if ($resolveDispute) $pdo->commit();
        respond(200, ['success' => true, 'data' => $row]);
    }

    if ($method === 'DELETE') {
        if (!$id) respond(400, ['success' => false, 'message' => 'ID wajib diisi.']);
        $statement = $pdo->prepare("DELETE FROM `{$table}` WHERE id = ?");
        $statement->execute([$id]);
        if (!$statement->rowCount()) respond(404, ['success' => false, 'message' => 'Data tidak ditemukan.']);
        respond(200, ['success' => true, 'data' => ['id' => $id]]);
    }

    header('Allow: GET, POST, PUT, DELETE, OPTIONS');
    respond(405, ['success' => false, 'message' => 'Metode HTTP tidak diizinkan.']);
} catch (PDOException $error) {
    if (isset($pdo) && $pdo->inTransaction()) $pdo->rollBack();
    error_log($error->getMessage());
    respond(500, ['success' => false, 'message' => 'Kesalahan database. Periksa skema dan konfigurasi koneksi.']);
} catch (Throwable $error) {
    if (isset($pdo) && $pdo->inTransaction()) $pdo->rollBack();
    error_log($error->getMessage());
    respond(500, ['success' => false, 'message' => 'Kesalahan server.']);
}
