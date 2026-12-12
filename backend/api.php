<?php
declare(strict_types=1);

require_once __DIR__ . '/config.php';
require_once __DIR__ . '/collector_metrics.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

const MINIMUM_COLLECTOR_DEPOSIT = 50000;

function respond(int $status, array $body): never
{
    global $pdo, $uploadedImagePaths;
    if ($status >= 400 && isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        try {
            $pdo->rollBack();
        } catch (PDOException $error) {
            error_log('Unable to roll back API transaction: ' . $error->getMessage());
        }
    }
    if ($status >= 400 && isset($uploadedImagePaths) && $uploadedImagePaths) {
        cleanup_uploaded_images($uploadedImagePaths);
        $uploadedImagePaths = [];
    }
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function rollback_api_transaction(?PDO $pdo): void
{
    if (!$pdo || !$pdo->inTransaction()) return;
    try {
        $pdo->rollBack();
    } catch (PDOException $error) {
        error_log('Unable to roll back API transaction: ' . $error->getMessage());
    }
}

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$resources = [
    'users' => [
        'table' => 'users',
        'fields' => ['name', 'email', 'phone', 'role', 'status', 'password', 'avatar_image'],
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
        'fields' => ['user_id', 'name', 'owner', 'phone', 'address', 'district', 'open_time', 'close_time', 'accepted_categories', 'distance_km', 'rating', 'transaction_count', 'is_open', 'is_verified', 'review_note', 'ktp_image', 'shop_image'],
        'filters' => ['id', 'user_id', 'district', 'is_open', 'is_verified', 'review_note'],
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
        'fields' => ['code', 'user_id', 'collector_id', 'status', 'pickup_date', 'time_slot', 'scheduled_at', 'picked_at', 'weighed_at', 'completed_at', 'cancelled_by', 'address', 'notes', 'cancel_reason', 'items', 'estimated_weight', 'estimated_total', 'final_weight', 'final_total', 'photo_image'],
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
        respond(422, ['success' => false, 'message' => 'Data JSON tidak valid.']);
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

function ensure_image_schema(PDO $pdo): void
{
    $columns = [
        'users' => ['avatar_image' => "VARCHAR(255) NOT NULL DEFAULT ''"],
        'collectors' => [
            'ktp_image' => "VARCHAR(255) NOT NULL DEFAULT ''",
            'shop_image' => "VARCHAR(255) NOT NULL DEFAULT ''",
        ],
        'pickup_requests' => ['photo_image' => "VARCHAR(255) NOT NULL DEFAULT ''"],
    ];
    foreach ($columns as $table => $tableColumns) {
        foreach ($tableColumns as $column => $definition) {
            $query = $pdo->query("SHOW COLUMNS FROM `{$table}` LIKE " . $pdo->quote($column));
            if (!$query->fetch()) {
                try {
                    $pdo->exec("ALTER TABLE `{$table}` ADD COLUMN `{$column}` {$definition}");
                } catch (PDOException $error) {
                    $recheck = $pdo->query(
                        "SHOW COLUMNS FROM `{$table}` LIKE " . $pdo->quote($column),
                    );
                    if (!$recheck->fetch()) throw $error;
                }
            }
        }
    }
}

function ensure_schema_v2(PDO $pdo): void
{
    ensure_image_schema($pdo);

    $columnQuery = $pdo->prepare(
        'SELECT COLUMN_TYPE, IS_NULLABLE FROM information_schema.COLUMNS '
        . 'WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?'
    );
    $columnQuery->execute(['pickup_requests', 'collector_id']);
    $collectorColumn = $columnQuery->fetch();
    if ($collectorColumn && $collectorColumn['IS_NULLABLE'] !== 'YES') {
        $pdo->exec('ALTER TABLE pickup_requests MODIFY collector_id BIGINT UNSIGNED NULL');
    }

    $columnQuery->execute(['pickup_requests', 'status']);
    $statusColumn = $columnQuery->fetch();
    if ($statusColumn && !str_contains($statusColumn['COLUMN_TYPE'], "'dijemput'")) {
        $pdo->exec(
            "ALTER TABLE pickup_requests MODIFY status "
            . "ENUM('menunggu','dijadwalkan','dijemput','ditimbang','selesai','dibatalkan') "
            . "NOT NULL DEFAULT 'menunggu'"
        );
    }

    $columns = [
        'scheduled_at' => 'DATETIME NULL',
        'picked_at' => 'DATETIME NULL',
        'weighed_at' => 'DATETIME NULL',
        'completed_at' => 'DATETIME NULL',
        'cancelled_by' => 'VARCHAR(16) NULL',
    ];
    foreach ($columns as $column => $definition) {
        $columnQuery->execute(['pickup_requests', $column]);
        if (!$columnQuery->fetch()) {
            try {
                $pdo->exec("ALTER TABLE pickup_requests ADD COLUMN `{$column}` {$definition}");
            } catch (PDOException $error) {
                $columnQuery->execute(['pickup_requests', $column]);
                if (!$columnQuery->fetch()) throw $error;
            }
        }
    }

    $pdo->exec(
        'CREATE TABLE IF NOT EXISTS material_price_history ('
        . 'id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, '
        . 'material_id BIGINT UNSIGNED NOT NULL, '
        . 'index_price INT UNSIGNED NOT NULL, '
        . 'recorded_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, '
        . 'INDEX idx_material_price_history_material_recorded (material_id, recorded_at), '
        . 'FOREIGN KEY (material_id) REFERENCES materials(id) ON DELETE CASCADE'
        . ')'
    );

    $constraintQuery = $pdo->prepare(
        'SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS '
        . 'WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND CONSTRAINT_NAME = ?'
    );
    foreach ([
        ['materials', 'chk_materials_prices', 'price_min > 0 AND price_min <= index_price AND index_price <= price_max'],
        ['pickup_requests', 'chk_pickup_requests_estimated_weight', 'estimated_weight >= 1'],
    ] as [$table, $constraint, $condition]) {
        $constraintQuery->execute([$table, $constraint]);
        if ((int)$constraintQuery->fetchColumn() > 0) continue;
        try {
            $pdo->exec("ALTER TABLE `{$table}` ADD CONSTRAINT `{$constraint}` CHECK ({$condition})");
        } catch (PDOException $error) {
            $constraintQuery->execute([$table, $constraint]);
            if ((int)$constraintQuery->fetchColumn() === 0) {
                error_log("Optional schema check {$constraint} was not added: {$error->getMessage()}");
            }
        }
    }
}

function private_storage_root(): string
{
    $configured = getenv('RONGSOKKU_PRIVATE_STORAGE');
    return $configured !== false && $configured !== ''
        ? rtrim($configured, DIRECTORY_SEPARATOR)
        : dirname(dirname(__DIR__)) . DIRECTORY_SEPARATOR . 'rongsokku_private';
}

function store_private_image(array $file, string $directory, int $maxBytes): string
{
    $error = $file['error'] ?? UPLOAD_ERR_NO_FILE;
    if ($error !== UPLOAD_ERR_OK) {
        $status = in_array($error, [UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE], true)
            ? 413
            : 422;
        respond($status, ['success' => false, 'message' => 'Foto gagal diunggah.']);
    }
    if (($file['size'] ?? 0) < 1 || $file['size'] > $maxBytes) {
        respond(413, ['success' => false, 'message' => 'Ukuran foto melewati batas.']);
    }
    $temporaryFile = $file['tmp_name'] ?? '';
    if ($temporaryFile === '' || !is_uploaded_file($temporaryFile)) {
        respond(422, ['success' => false, 'message' => 'File foto tidak valid.']);
    }

    $mime = (new finfo(FILEINFO_MIME_TYPE))->file($temporaryFile);
    $extensions = [
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
    ];
    if (!isset($extensions[$mime])) {
        respond(422, ['success' => false, 'message' => 'Gunakan foto JPG, PNG, atau WebP.']);
    }

    $root = private_storage_root();
    $targetDirectory = $root . DIRECTORY_SEPARATOR . $directory;
    if (!is_dir($targetDirectory)
        && !mkdir($targetDirectory, 0750, true)
        && !is_dir($targetDirectory)) {
        respond(500, ['success' => false, 'message' => 'Folder foto privat tidak tersedia.']);
    }
    $relativePath = $directory . '/' . bin2hex(random_bytes(16)) . '.' . $extensions[$mime];
    if (!move_uploaded_file(
        $temporaryFile,
        $root . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $relativePath),
    )) {
        respond(500, ['success' => false, 'message' => 'Gagal menyimpan foto.']);
    }
    return $relativePath;
}

function cleanup_uploaded_images(array $paths): void
{
    $root = private_storage_root();
    foreach ($paths as $path) {
        $file = $root . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $path);
        if (is_file($file) && !unlink($file)) {
            error_log('Unable to remove incomplete private image upload.');
        }
    }
}

function issue_session_token(array $user): string
{
    if (session_status() === PHP_SESSION_ACTIVE) session_write_close();
    if (!session_start(['use_cookies' => 0, 'use_strict_mode' => 1])) {
        throw new RuntimeException('Unable to start an authenticated session.');
    }
    session_regenerate_id(true);
    $_SESSION = [
        'user_id' => (int)$user['id'],
        'expires_at' => time() + 43200,
    ];
    $token = session_id();
    session_write_close();
    return $token;
}

function bearer_session_token(): ?string
{
    $authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
    if ($authorization === '' && function_exists('getallheaders')) {
        foreach (getallheaders() as $name => $value) {
            if (strtolower($name) === 'authorization') {
                $authorization = $value;
                break;
            }
        }
    }
    if (!preg_match('/^Bearer ([A-Za-z0-9,-]+)$/', $authorization, $matches)) {
        return null;
    }
    return $matches[1];
}

function authenticated_user_id(): ?int
{
    $token = bearer_session_token();
    if ($token === null) return null;
    if (session_status() === PHP_SESSION_ACTIVE) session_write_close();
    session_id($token);
    if (!session_start(['use_cookies' => 0, 'use_strict_mode' => 1])) {
        return null;
    }
    $userId = filter_var($_SESSION['user_id'] ?? null, FILTER_VALIDATE_INT);
    $expiresAt = filter_var($_SESSION['expires_at'] ?? null, FILTER_VALIDATE_INT);
    session_write_close();
    return $userId !== false && $userId > 0
        && $expiresAt !== false && $expiresAt > time()
        ? $userId
        : null;
}

function destroy_authenticated_session(): void
{
    $token = bearer_session_token();
    if ($token === null) return;
    if (session_status() === PHP_SESSION_ACTIVE) session_write_close();
    session_id($token);
    if (!session_start(['use_cookies' => 0, 'use_strict_mode' => 1])) return;
    $_SESSION = [];
    session_destroy();
}

function current_user(PDO $pdo): ?array
{
    $userId = authenticated_user_id();
    if ($userId === null) return null;

    $statement = $pdo->prepare('SELECT * FROM users WHERE id = ?');
    $statement->execute([$userId]);
    $user = $statement->fetch();
    return !$user || $user['status'] === 'inactive' ? null : $user;
}

function require_auth(PDO $pdo): array
{
    $user = current_user($pdo);
    if ($user === null) {
        respond(401, ['success' => false, 'message' => 'Silakan masuk kembali. Sesi tidak valid atau telah berakhir.']);
    }
    return $user;
}

function require_role(array $user, string ...$roles): array
{
    if (!in_array($user['role'], $roles, true)) {
        respond(403, ['success' => false, 'message' => 'Anda tidak berhak melakukan tindakan ini.']);
    }
    return $user;
}

function current_collector(PDO $pdo, array $user): array
{
    require_role($user, 'pengepul');
    $statement = $pdo->prepare('SELECT * FROM collectors WHERE user_id = ? LIMIT 1');
    $statement->execute([$user['id']]);
    $collector = $statement->fetch();
    if (!$collector) {
        respond(403, ['success' => false, 'message' => 'Profil pengepul tidak ditemukan.']);
    }
    return $collector;
}

function require_verified_collector(PDO $pdo, array $user): array
{
    $collector = current_collector($pdo, $user);
    if ((int)$collector['is_verified'] !== 1) {
        respond(403, ['success' => false, 'message' => 'Fitur ini hanya tersedia untuk pengepul terverifikasi.']);
    }
    return $collector;
}

function send_private_image(PDO $pdo): never
{
    $user = require_auth($pdo);
    $userId = (int)$user['id'];
    $role = $user['role'];
    $kind = $_GET['kind'] ?? '';
    $id = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);
    if (!$id || !in_array($kind, [
        'collector_ktp', 'collector_shop', 'user_avatar',
        'pickup_photo', 'topup_proof',
    ], true)) {
        respond(400, ['success' => false, 'message' => 'Referensi foto tidak valid.']);
    }

    $query = match ($kind) {
        'collector_ktp' => $pdo->prepare(
            'SELECT user_id AS owner_id, ktp_image AS image_path FROM collectors WHERE id = ?'
        ),
        'collector_shop' => $pdo->prepare(
            'SELECT user_id AS owner_id, shop_image AS image_path FROM collectors WHERE id = ?'
        ),
        'user_avatar' => $pdo->prepare(
            'SELECT id AS owner_id, avatar_image AS image_path FROM users WHERE id = ?'
        ),
        'pickup_photo' => $pdo->prepare(
            'SELECT user_id AS owner_id, collector_id, photo_image AS image_path FROM pickup_requests WHERE id = ?'
        ),
        'topup_proof' => $pdo->prepare(
            'SELECT collectors.user_id AS owner_id, topups.proof_image AS image_path '
            . 'FROM topups JOIN collectors ON collectors.id = topups.collector_id '
            . 'WHERE topups.id = ?'
        ),
    };
    $query->execute([$id]);
    $image = $query->fetch();
    if (!$image) respond(404, ['success' => false, 'message' => 'Foto tidak ditemukan.']);

    $isOwner = (int)$image['owner_id'] === $userId;
    if ($kind === 'pickup_photo' && !$isOwner) {
        $collectorOwner = $pdo->prepare('SELECT user_id FROM collectors WHERE id = ?');
        $collectorOwner->execute([$image['collector_id']]);
        $isOwner = (int)$collectorOwner->fetchColumn() === $userId;
    }
    if ($role !== 'admin' && !$isOwner) {
        respond(403, ['success' => false, 'message' => 'Tidak berhak melihat foto ini.']);
    }
    $path = (string)$image['image_path'];
    if ($path === '') respond(404, ['success' => false, 'message' => 'Foto belum diunggah.']);

    if (str_starts_with($path, 'uploads/topup_proofs/')) {
        $filePath = realpath(__DIR__ . DIRECTORY_SEPARATOR . $path);
        $publicProofRoot = realpath(__DIR__ . DIRECTORY_SEPARATOR . 'uploads/topup_proofs');
        if ($filePath === false || $publicProofRoot === false
            || !str_starts_with($filePath, $publicProofRoot . DIRECTORY_SEPARATOR)) {
            respond(404, ['success' => false, 'message' => 'File foto tidak ditemukan.']);
        }
    } else {
        $storageRoot = realpath(private_storage_root());
        $filePath = realpath(
            private_storage_root() . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $path),
        );
        if ($storageRoot === false || $filePath === false
            || !str_starts_with($filePath, $storageRoot . DIRECTORY_SEPARATOR)) {
            respond(404, ['success' => false, 'message' => 'File foto tidak ditemukan.']);
        }
    }
    $mime = (new finfo(FILEINFO_MIME_TYPE))->file($filePath);
    if (!in_array($mime, ['image/jpeg', 'image/png', 'image/webp'], true)) {
        respond(415, ['success' => false, 'message' => 'Jenis foto tidak didukung.']);
    }
    header_remove('Content-Type');
    header('Content-Type: ' . $mime);
    header('Cache-Control: private, no-store');
    header('X-Content-Type-Options: nosniff');
    readfile($filePath);
    exit;
}

function input_id(): ?int
{
    $value = $_GET['id'] ?? null;
    if ($value === null || $value === '') return null;
    $id = filter_var($value, FILTER_VALIDATE_INT);
    if ($id === false || $id < 1) {
        respond(422, ['success' => false, 'message' => 'ID tidak valid.']);
    }
    return $id;
}

function require_nonempty_string(array $body, string $field, string $message): string
{
    $value = trim((string)($body[$field] ?? ''));
    if ($value === '') respond(422, ['success' => false, 'message' => $message]);
    return $value;
}

function require_positive_int(mixed $value, string $message): int
{
    $number = filter_var($value, FILTER_VALIDATE_INT);
    if ($number === false || $number < 1) {
        respond(422, ['success' => false, 'message' => $message]);
    }
    return $number;
}

function json_row(array $row, array $fields): array
{
    return decode_json_fields($row, $fields);
}

function fetch_pickup(PDO $pdo, int $id): ?array
{
    $statement = $pdo->prepare(
        'SELECT pickup_requests.*, collectors.name AS collector_name, '
        . 'users.name AS user_name, users.phone AS user_phone FROM pickup_requests '
        . 'LEFT JOIN collectors ON collectors.id = pickup_requests.collector_id '
        . 'JOIN users ON users.id = pickup_requests.user_id '
        . 'WHERE pickup_requests.id = ?'
    );
    $statement->execute([$id]);
    $row = $statement->fetch();
    return $row ? json_row($row, ['address', 'items']) : null;
}

function pickup_access(PDO $pdo, array $user, array $request): bool
{
    if ($user['role'] === 'admin') return true;
    if ($user['role'] === 'warga') return (int)$request['user_id'] === (int)$user['id'];
    if ($user['role'] !== 'pengepul') return false;
    $collector = current_collector($pdo, $user);
    return $request['collector_id'] !== null
        && (int)$request['collector_id'] === (int)$collector['id'];
}

function handle_stats(PDO $pdo): never
{
    $statement = $pdo->query(
        "SELECT
            COALESCE((SELECT SUM(final_weight) FROM transactions WHERE status = 'selesai'), 0)
                AS total_kg_selesai,
            (SELECT COUNT(*) FROM transactions WHERE status = 'selesai')
                AS transaksi_selesai,
            (SELECT COUNT(*) FROM collectors WHERE is_verified = 1)
                AS pengepul_terverifikasi"
    );
    respond(200, ['success' => true, 'data' => $statement->fetch()]);
}

function handle_collector_metrics(PDO $pdo, int $collectorId, ?array $user): never
{
    $collectorQuery = $pdo->prepare(
        'SELECT id, user_id, is_verified FROM collectors WHERE id = ?'
    );
    $collectorQuery->execute([$collectorId]);
    $collector = $collectorQuery->fetch();
    if (!$collector) {
        respond(404, ['success' => false, 'message' => 'Lapak tidak ditemukan.']);
    }
    $isOwner = (int)$collector['user_id'] === (int)($user['id'] ?? 0);
    $isAdmin = ($user['role'] ?? '') === 'admin';
    if ((int)$collector['is_verified'] !== 1 && !$isOwner && !$isAdmin) {
        respond(404, ['success' => false, 'message' => 'Lapak tidak ditemukan.']);
    }

    $requestQuery = $pdo->prepare(
        'SELECT id, pickup_date, time_slot, picked_at, scheduled_at, status, cancelled_by '
        . 'FROM pickup_requests WHERE collector_id = ?'
    );
    $requestQuery->execute([$collectorId]);
    $requests = $requestQuery->fetchAll();

    $disputeQuery = $pdo->prepare(
        'SELECT disputes.request_id, disputes.resolution, disputes.status '
        . 'FROM disputes JOIN pickup_requests '
        . 'ON pickup_requests.id = disputes.request_id '
        . 'WHERE pickup_requests.collector_id = ?'
    );
    $disputeQuery->execute([$collectorId]);
    respond(200, [
        'success' => true,
        'data' => calculate_collector_metrics($requests, $disputeQuery->fetchAll()),
    ]);
}

function handle_get(PDO $pdo, string $resource, ?array $user, ?int $id): never
{
    if ($resource === 'stats') handle_stats($pdo);

    $where = [];
    $values = [];
    $table = $resource;
    $columns = '*';
    $jsonFields = [];

    if ($resource === 'materials') {
        foreach (['id', 'category'] as $field) {
            if (isset($_GET[$field])) {
                $where[] = "`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
    } elseif ($resource === 'material_price_history') {
        if ($id !== null) {
            $where[] = 'id = ?';
            $values[] = $id;
        }
        if (isset($_GET['material_id'])) {
            $materialId = filter_var($_GET['material_id'], FILTER_VALIDATE_INT);
            if ($materialId === false || $materialId < 1) {
                respond(422, ['success' => false, 'message' => 'ID material tidak valid.']);
            }
            $where[] = 'material_id = ?';
            $values[] = $materialId;
        }
        if (isset($_GET['days'])) {
            $days = filter_var($_GET['days'], FILTER_VALIDATE_INT);
            if ($days === false || $days < 1 || $days > 3650) {
                respond(422, ['success' => false, 'message' => 'Rentang hari harus antara 1 dan 3650.']);
            }
            $since = (new DateTimeImmutable())->modify("-{$days} days")->format('Y-m-d H:i:s');
            $where[] = 'recorded_at >= ?';
            $values[] = $since;
        }
    } elseif ($resource === 'users') {
        if (($user['role'] ?? null) !== 'admin') {
            if ($id !== null && $id !== (int)$user['id']) {
                respond(403, ['success' => false, 'message' => 'Tidak berhak melihat akun ini.']);
            }
            $where[] = 'id = ?';
            $values[] = $user['id'];
        } else {
            foreach (['id', 'email', 'role', 'status'] as $field) {
                if (isset($_GET[$field])) {
                    $where[] = "`{$field}` = ?";
                    $values[] = $_GET[$field];
                }
            }
        }
    } elseif ($resource === 'addresses') {
        require_auth($pdo);
        if (($user['role'] ?? null) !== 'admin') {
            if ($id !== null) {
                $ownerQuery = $pdo->prepare('SELECT user_id FROM addresses WHERE id = ?');
                $ownerQuery->execute([$id]);
                $ownerId = $ownerQuery->fetchColumn();
                if ($ownerId !== false && (int)$ownerId !== (int)$user['id']) {
                    respond(403, ['success' => false, 'message' => 'Tidak berhak melihat alamat pengguna lain.']);
                }
            }
            if (isset($_GET['user_id']) && (int)$_GET['user_id'] !== (int)$user['id']) {
                respond(403, ['success' => false, 'message' => 'Tidak berhak melihat alamat pengguna lain.']);
            }
            $where[] = 'user_id = ?';
            $values[] = $user['id'];
        }
        if ($id !== null) {
            $where[] = 'id = ?';
            $values[] = $id;
        }
    } elseif ($resource === 'collectors') {
        $table = 'collectors';
        $columns = 'collectors.*, (SELECT email FROM users WHERE users.id = collectors.user_id) AS user_email';
        if (($user['role'] ?? null) !== 'admin') {
            $where[] = '(is_verified = 1 OR user_id = ?)';
            $values[] = $user['id'] ?? 0;
        }
        foreach (['id', 'user_id', 'district', 'is_open', 'is_verified', 'review_note'] as $field) {
            if (isset($_GET[$field]) && (($user['role'] ?? null) === 'admin' || $field !== 'is_verified')) {
                $where[] = "collectors.`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
    } elseif ($resource === 'collector_prices') {
        foreach (['id', 'collector_id', 'material_id'] as $field) {
            if (isset($_GET[$field])) {
                $where[] = "`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
    } elseif ($resource === 'pickup_requests') {
        $table = 'pickup_requests';
        $columns = 'pickup_requests.*, collectors.name AS collector_name, '
            . 'users.name AS user_name';
        if ($user['role'] !== 'pengepul' || ($_GET['open'] ?? '') !== '1') {
            $columns .= ', users.phone AS user_phone';
        }
        $table .= ' LEFT JOIN collectors ON collectors.id = pickup_requests.collector_id '
            . 'JOIN users ON users.id = pickup_requests.user_id';
        if ($user['role'] === 'admin') {
            foreach (['id', 'code', 'user_id', 'collector_id', 'status'] as $field) {
                if (isset($_GET[$field])) {
                    $where[] = "pickup_requests.`{$field}` = ?";
                    $values[] = $_GET[$field];
                }
            }
        } elseif ($user['role'] === 'warga') {
            if (isset($_GET['user_id']) && (int)$_GET['user_id'] !== (int)$user['id']) {
                respond(403, ['success' => false, 'message' => 'Tidak berhak melihat permintaan warga lain.']);
            }
            $where[] = 'pickup_requests.user_id = ?';
            $values[] = $user['id'];
            foreach (['id', 'code', 'status'] as $field) {
                if (isset($_GET[$field])) {
                    $where[] = "pickup_requests.`{$field}` = ?";
                    $values[] = $_GET[$field];
                }
            }
        } else {
            $collector = current_collector($pdo, $user);
            if (($_GET['open'] ?? '') === '1') {
                if ((int)$collector['is_verified'] !== 1) {
                    respond(403, ['success' => false, 'message' => 'Hanya pengepul terverifikasi yang dapat melihat permintaan terbuka.']);
                }
                $where[] = "pickup_requests.collector_id IS NULL AND pickup_requests.status = 'menunggu'";
                if (isset($_GET['kecamatan']) && trim((string)$_GET['kecamatan']) !== '') {
                    $where[] = "JSON_UNQUOTE(JSON_EXTRACT(pickup_requests.address, '$.kecamatan')) = ?";
                    $values[] = trim((string)$_GET['kecamatan']);
                }
            } else {
                $where[] = 'pickup_requests.collector_id = ?';
                $values[] = $collector['id'];
                foreach (['id', 'code', 'status'] as $field) {
                    if (isset($_GET[$field])) {
                        $where[] = "pickup_requests.`{$field}` = ?";
                        $values[] = $_GET[$field];
                    }
                }
            }
        }
        $jsonFields = ['address', 'items'];
    } elseif ($resource === 'transactions') {
        require_auth($pdo);
        require_role($user, 'admin', 'warga', 'pengepul');
        $table = 'transactions JOIN pickup_requests ON pickup_requests.id = transactions.request_id';
        if ($user['role'] === 'warga') {
            $where[] = 'pickup_requests.user_id = ?';
            $values[] = $user['id'];
        } elseif ($user['role'] === 'pengepul') {
            $collector = current_collector($pdo, $user);
            $where[] = 'pickup_requests.collector_id = ?';
            $values[] = $collector['id'];
        }
        foreach (['id', 'request_id', 'status'] as $field) {
            if (isset($_GET[$field])) {
                $where[] = "transactions.`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
        $columns = 'transactions.*';
        $jsonFields = ['details'];
    } elseif ($resource === 'topups') {
        require_auth($pdo);
        require_role($user, 'admin', 'pengepul');
        $table = 'topups JOIN collectors ON collectors.id = topups.collector_id';
        if ($user['role'] === 'pengepul') {
            $collector = current_collector($pdo, $user);
            $where[] = 'topups.collector_id = ?';
            $values[] = $collector['id'];
        }
        $columns = 'topups.*, collectors.name AS collector_name';
        foreach (['id', 'code', 'collector_id', 'status'] as $field) {
            if (isset($_GET[$field])) {
                $where[] = "topups.`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
    } elseif ($resource === 'disputes') {
        require_auth($pdo);
        require_role($user, 'admin', 'warga', 'pengepul');
        $table = 'disputes JOIN pickup_requests ON pickup_requests.id = disputes.request_id';
        if ($user['role'] === 'warga') {
            $where[] = 'pickup_requests.user_id = ?';
            $values[] = $user['id'];
        } elseif ($user['role'] === 'pengepul') {
            $collector = current_collector($pdo, $user);
            $where[] = 'pickup_requests.collector_id = ?';
            $values[] = $collector['id'];
        }
        $columns = 'disputes.*';
        foreach (['id', 'code', 'request_id', 'status'] as $field) {
            if (isset($_GET[$field])) {
                $where[] = "disputes.`{$field}` = ?";
                $values[] = $_GET[$field];
            }
        }
    } else {
        respond(404, ['success' => false, 'message' => 'Resource tidak dikenal.']);
    }

    $sql = "SELECT {$columns} FROM {$table}"
        . ($where ? ' WHERE ' . implode(' AND ', $where) : '')
        . ($resource === 'material_price_history'
            ? ' ORDER BY recorded_at DESC, id DESC'
            : ' ORDER BY id DESC');
    $statement = $pdo->prepare($sql);
    $statement->execute($values);
    $rows = $statement->fetchAll();

    if ($id !== null && $resource === 'pickup_requests' && !$rows) {
        $exists = $pdo->prepare('SELECT user_id, collector_id FROM pickup_requests WHERE id = ?');
        $exists->execute([$id]);
        $target = $exists->fetch();
        if ($target && !pickup_access($pdo, $user, $target)) {
            respond(403, ['success' => false, 'message' => 'Tidak berhak melihat permintaan ini.']);
        }
    }

    foreach ($rows as &$row) {
        if ($resource === 'users') $row = public_user($row);
        if ($jsonFields) $row = json_row($row, $jsonFields);
        if ($resource === 'collectors') {
            $own = $user !== null && (int)$row['user_id'] === (int)$user['id'];
            if (!$own && ($user['role'] ?? null) !== 'admin') {
                unset($row['ktp_image'], $row['shop_image']);
            }
        }
    }
    unset($row);

    if ($id !== null) {
        $selected = null;
        foreach ($rows as $row) {
            if ((int)($row['id'] ?? 0) === $id) {
                $selected = $row;
                break;
            }
        }
        respond(200, ['success' => true, 'data' => $selected]);
    }
    respond(200, ['success' => true, 'data' => $rows]);
}

function insert_row(PDO $pdo, string $table, array $values): int
{
    $columns = array_keys($values);
    $quoted = implode(', ', array_map(static fn($field) => "`{$field}`", $columns));
    $marks = implode(', ', array_fill(0, count($columns), '?'));
    $statement = $pdo->prepare("INSERT INTO `{$table}` ({$quoted}) VALUES ({$marks})");
    $statement->execute(array_values($values));
    return (int)$pdo->lastInsertId();
}

function update_row(PDO $pdo, string $table, int $id, array $values): void
{
    if (!$values) respond(422, ['success' => false, 'message' => 'Tidak ada perubahan untuk disimpan.']);
    $sets = implode(', ', array_map(static fn($field) => "`{$field}` = ?", array_keys($values)));
    $statement = $pdo->prepare("UPDATE `{$table}` SET {$sets} WHERE id = ?");
    $statement->execute([...array_values($values), $id]);
}

function positive_weight(mixed $value, string $message, bool $allowZero = false): float
{
    if (!is_numeric($value)) respond(422, ['success' => false, 'message' => $message]);
    $weight = (float)$value;
    if (!is_finite($weight) || $weight < 0 || (!$allowZero && $weight <= 0)) {
        respond(422, ['success' => false, 'message' => $message]);
    }
    return round($weight, 2);
}

function valid_pickup_date(mixed $value): string
{
    $date = is_string($value) ? DateTimeImmutable::createFromFormat('!Y-m-d', $value) : false;
    $errors = DateTimeImmutable::getLastErrors();
    if (!$date || ($errors && ($errors['warning_count'] || $errors['error_count']))
        || $date->format('Y-m-d') !== $value
        || $date->format('Y-m-d') < date('Y-m-d')) {
        respond(422, ['success' => false, 'message' => 'Tanggal penjemputan harus hari ini atau setelahnya.']);
    }
    return $date->format('Y-m-d');
}

function add_material_price_history(PDO $pdo, int $materialId, int $price): void
{
    $statement = $pdo->prepare(
        'INSERT INTO material_price_history (material_id, index_price) VALUES (?, ?)'
    );
    $statement->execute([$materialId, $price]);
}

function validate_material(array $body, bool $partial = false): array
{
    $values = [];
    foreach (['name', 'category', 'emoji'] as $field) {
        if (array_key_exists($field, $body)) {
            $values[$field] = trim((string)$body[$field]);
            if ($field === 'name' && $values[$field] === '') {
                respond(422, ['success' => false, 'message' => 'Nama material wajib diisi.']);
            }
        } elseif (!$partial && $field === 'name') {
            respond(422, ['success' => false, 'message' => 'Nama material wajib diisi.']);
        }
    }
    foreach (['price_min', 'index_price', 'price_max'] as $field) {
        if (array_key_exists($field, $body)) {
            $values[$field] = filter_var($body[$field], FILTER_VALIDATE_INT);
            if ($values[$field] === false || $values[$field] < 1) {
                respond(422, ['success' => false, 'message' => 'Harga material harus lebih besar dari nol.']);
            }
        } elseif (!$partial) {
            respond(422, ['success' => false, 'message' => 'Rentang harga material wajib diisi.']);
        }
    }
    return $values;
}

function validate_address(array $body, bool $partial = false): array
{
    $values = [];
    foreach (['label', 'detail', 'kelurahan', 'kecamatan', 'patokan'] as $field) {
        if (array_key_exists($field, $body)) {
            $values[$field] = trim((string)$body[$field]);
            if ($field !== 'patokan' && $values[$field] === '') {
                respond(422, ['success' => false, 'message' => 'Lengkapi alamat, kelurahan, dan kecamatan.']);
            }
        } elseif (!$partial && $field !== 'patokan') {
            respond(422, ['success' => false, 'message' => 'Lengkapi alamat, kelurahan, dan kecamatan.']);
        }
    }
    if (array_key_exists('is_primary', $body)) {
        $values['is_primary'] = filter_var($body['is_primary'], FILTER_VALIDATE_BOOL, FILTER_NULL_ON_FAILURE);
        if ($values['is_primary'] === null) {
            respond(422, ['success' => false, 'message' => 'Status alamat utama tidak valid.']);
        }
        $values['is_primary'] = (int)$values['is_primary'];
    }
    return $values;
}

function handle_post(PDO $pdo, string $resource, array $user, array $body, array &$uploadedImagePaths): never
{
    if ($resource === 'users') {
        $name = require_nonempty_string($body, 'name', 'Nama wajib diisi.');
        $email = strtolower(require_nonempty_string($body, 'email', 'Email wajib diisi.'));
        $password = (string)($body['password'] ?? '');
        if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
            respond(422, ['success' => false, 'message' => 'Alamat email tidak valid.']);
        }
        if (strlen($password) < 8) {
            respond(422, ['success' => false, 'message' => 'Kata sandi minimal 8 karakter.']);
        }
        $id = insert_row($pdo, 'users', [
            'name' => $name,
            'email' => $email,
            'phone' => trim((string)($body['phone'] ?? '')),
            'role' => 'warga',
            'status' => 'active',
            'password_hash' => password_hash($password, PASSWORD_DEFAULT),
        ]);
        $statement = $pdo->prepare('SELECT * FROM users WHERE id = ?');
        $statement->execute([$id]);
        $created = $statement->fetch();
        $created['session_token'] = issue_session_token($created);
        respond(201, ['success' => true, 'data' => public_user($created)]);
    }

    if ($resource === 'materials') {
        require_role($user, 'admin');
        $values = validate_material($body);
        if ($values['price_min'] > $values['index_price']
            || $values['index_price'] > $values['price_max']) {
            respond(422, ['success' => false, 'message' => 'Harga indeks harus berada di antara harga minimum dan maksimum.']);
        }
        $pdo->beginTransaction();
        $id = insert_row($pdo, 'materials', $values);
        add_material_price_history($pdo, $id, $values['index_price']);
        $pdo->commit();
        $statement = $pdo->prepare('SELECT * FROM materials WHERE id = ?');
        $statement->execute([$id]);
        respond(201, ['success' => true, 'data' => $statement->fetch()]);
    }

    if ($resource === 'addresses') {
        if ($user['role'] !== 'admin') $body['user_id'] = (int)$user['id'];
        $targetUserId = $user['role'] === 'admin'
            ? require_positive_int($body['user_id'] ?? null, 'Akun pemilik alamat tidak valid.')
            : (int)$user['id'];
        $values = validate_address($body);
        $values['user_id'] = $targetUserId;
        if (!array_key_exists('is_primary', $values)) $values['is_primary'] = 0;
        $pdo->beginTransaction();
        $lockUser = $pdo->prepare('SELECT id FROM users WHERE id = ? FOR UPDATE');
        $lockUser->execute([$targetUserId]);
        if (!$lockUser->fetch()) {
            $pdo->rollBack();
            respond(422, ['success' => false, 'message' => 'Akun pemilik alamat tidak ditemukan.']);
        }
        if ($values['is_primary'] === 1) {
            $clear = $pdo->prepare('UPDATE addresses SET is_primary = 0 WHERE user_id = ?');
            $clear->execute([$targetUserId]);
        }
        $id = insert_row($pdo, 'addresses', $values);
        $pdo->commit();
        $statement = $pdo->prepare('SELECT * FROM addresses WHERE id = ?');
        $statement->execute([$id]);
        respond(201, ['success' => true, 'data' => $statement->fetch()]);
    }

    if ($resource === 'collectors') {
        require_role($user, 'admin');
        $allowed = [
            'user_id', 'name', 'owner', 'phone', 'address', 'district', 'open_time',
            'close_time', 'accepted_categories', 'distance_km', 'rating',
            'transaction_count', 'is_open', 'is_verified', 'review_note',
            'ktp_image', 'shop_image',
        ];
        $values = array_intersect_key($body, array_flip($allowed));
        if (!isset($values['user_id']) || !isset($values['name'])) {
            respond(422, ['success' => false, 'message' => 'Data lapak tidak lengkap.']);
        }
        if (isset($values['accepted_categories'])) {
            if (!is_array($values['accepted_categories'])) {
                respond(422, ['success' => false, 'message' => 'Kategori lapak tidak valid.']);
            }
            $values['accepted_categories'] = json_encode($values['accepted_categories'], JSON_UNESCAPED_UNICODE);
        }
        $id = insert_row($pdo, 'collectors', $values);
        $statement = $pdo->prepare('SELECT * FROM collectors WHERE id = ?');
        $statement->execute([$id]);
        respond(201, ['success' => true, 'data' => json_row($statement->fetch(), ['accepted_categories'])]);
    }

    if ($resource === 'collector_prices') {
        if ($user['role'] === 'admin') {
            $collectorId = require_positive_int($body['collector_id'] ?? null, 'ID lapak tidak valid.');
        } else {
            $collector = require_verified_collector($pdo, $user);
            $collectorId = (int)$collector['id'];
        }
        $materialId = require_positive_int($body['material_id'] ?? null, 'ID material tidak valid.');
        $price = require_positive_int($body['price'] ?? null, 'Harga pengepul harus lebih besar dari nol.');
        $materialCheck = $pdo->prepare('SELECT id FROM materials WHERE id = ?');
        $materialCheck->execute([$materialId]);
        if (!$materialCheck->fetch()) respond(422, ['success' => false, 'message' => 'Material tidak ditemukan.']);
        $id = insert_row($pdo, 'collector_prices', [
            'collector_id' => $collectorId,
            'material_id' => $materialId,
            'price' => $price,
        ]);
        $statement = $pdo->prepare('SELECT * FROM collector_prices WHERE id = ?');
        $statement->execute([$id]);
        respond(201, ['success' => true, 'data' => $statement->fetch()]);
    }

    if ($resource === 'topups') {
        $collector = require_verified_collector($pdo, $user);
        $collectorId = (int)$collector['id'];
        $code = require_nonempty_string($body, 'code', 'Kode top-up wajib diisi.');
        $amount = require_positive_int($body['amount'] ?? null, 'Nominal top-up harus lebih besar dari nol.');
        $sender = require_nonempty_string($body, 'sender', 'Nama pengirim wajib diisi.');
        if (!isset($_FILES['proof_image'])
            || ($_FILES['proof_image']['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) {
            respond(422, ['success' => false, 'message' => 'Bukti transfer wajib diunggah.']);
        }
        $proof = store_private_image($_FILES['proof_image'], 'topups', 5 * 1024 * 1024);
        $uploadedImagePaths[] = $proof;
        $id = insert_row($pdo, 'topups', [
            'code' => $code,
            'collector_id' => $collectorId,
            'amount' => $amount,
            'sender' => $sender,
            'status' => 'menunggu',
            'note' => '',
            'proof_image' => $proof,
        ]);
        $statement = $pdo->prepare('SELECT * FROM topups WHERE id = ?');
        $statement->execute([$id]);
        $uploadedImagePaths = [];
        respond(201, ['success' => true, 'data' => $statement->fetch()]);
    }

    if ($resource === 'pickup_requests' || $resource === 'disputes' || $resource === 'transactions') {
        respond(403, ['success' => false, 'message' => 'Gunakan aksi khusus untuk mengubah data ini.']);
    }
    respond(403, ['success' => false, 'message' => 'Tidak berhak membuat data pada resource ini.']);
}

function handle_material_put(PDO $pdo, int $id, array $body): never
{
    $select = $pdo->prepare('SELECT * FROM materials WHERE id = ?');
    $select->execute([$id]);
    $before = $select->fetch();
    if (!$before) respond(404, ['success' => false, 'message' => 'Material tidak ditemukan.']);

    $values = validate_material($body, true);
    if (!$values) respond(422, ['success' => false, 'message' => 'Tidak ada perubahan untuk disimpan.']);
    $next = array_merge($before, $values);
    if ((int)$next['price_min'] < 1
        || (int)$next['price_min'] > (int)$next['index_price']
        || (int)$next['index_price'] > (int)$next['price_max']) {
        respond(422, ['success' => false, 'message' => 'Harga indeks harus berada di antara harga minimum dan maksimum.']);
    }

    $pdo->beginTransaction();
    update_row($pdo, 'materials', $id, $values);
    if ((int)$before['index_price'] !== (int)$next['index_price']) {
        add_material_price_history($pdo, $id, (int)$next['index_price']);
    }
    $pdo->commit();
    $select->execute([$id]);
    respond(200, ['success' => true, 'data' => $select->fetch()]);
}

function handle_user_put(PDO $pdo, int $id, array $user, array $body): never
{
    $select = $pdo->prepare('SELECT * FROM users WHERE id = ?');
    $select->execute([$id]);
    $before = $select->fetch();
    if (!$before) respond(404, ['success' => false, 'message' => 'Akun tidak ditemukan.']);
    $isAdmin = $user['role'] === 'admin';
    if (!$isAdmin && (int)$user['id'] !== $id) {
        respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah akun ini.']);
    }
    if (!$isAdmin && (array_key_exists('role', $body) || array_key_exists('status', $body))) {
        respond(403, ['success' => false, 'message' => 'Hanya admin yang dapat mengubah peran atau status akun.']);
    }

    $allowed = $isAdmin
        ? ['name', 'email', 'phone', 'role', 'status', 'avatar_image']
        : ['name', 'email', 'phone', 'avatar_image'];
    $values = array_intersect_key($body, array_flip($allowed));
    if (isset($values['name']) && trim((string)$values['name']) === '') {
        respond(422, ['success' => false, 'message' => 'Nama wajib diisi.']);
    }
    if (isset($values['email'])) {
        $values['email'] = strtolower(trim((string)$values['email']));
        if (!filter_var($values['email'], FILTER_VALIDATE_EMAIL)) {
            respond(422, ['success' => false, 'message' => 'Alamat email tidak valid.']);
        }
    }
    if (isset($values['role']) && !in_array($values['role'], ['warga', 'pengepul', 'admin'], true)) {
        respond(422, ['success' => false, 'message' => 'Peran akun tidak valid.']);
    }
    if (isset($values['status']) && !in_array($values['status'], ['active', 'pending', 'inactive'], true)) {
        respond(422, ['success' => false, 'message' => 'Status akun tidak valid.']);
    }

    if (array_key_exists('password', $body) && (string)$body['password'] !== '') {
        $newPassword = (string)$body['password'];
        $oldPassword = (string)($body['old_password'] ?? '');
        if (strlen($newPassword) < 8) {
            respond(422, ['success' => false, 'message' => 'Kata sandi baru minimal 8 karakter.']);
        }
        if ($oldPassword === '' || !password_verify($oldPassword, $before['password_hash'])) {
            respond(422, ['success' => false, 'message' => 'Kata sandi lama tidak sesuai.']);
        }
        $values['password_hash'] = password_hash($newPassword, PASSWORD_DEFAULT);
    } elseif (array_key_exists('old_password', $body)) {
        respond(422, ['success' => false, 'message' => 'Masukkan kata sandi baru untuk mengganti kata sandi.']);
    }

    if (!$values) respond(422, ['success' => false, 'message' => 'Tidak ada perubahan untuk disimpan.']);
    update_row($pdo, 'users', $id, $values);
    $select->execute([$id]);
    respond(200, ['success' => true, 'data' => public_user($select->fetch())]);
}

function handle_collector_put(PDO $pdo, int $id, array $user, array $body): never
{
    $select = $pdo->prepare('SELECT * FROM collectors WHERE id = ?');
    $select->execute([$id]);
    $before = $select->fetch();
    if (!$before) respond(404, ['success' => false, 'message' => 'Lapak tidak ditemukan.']);
    $isAdmin = $user['role'] === 'admin';
    if (!$isAdmin && (int)$before['user_id'] !== (int)$user['id']) {
        respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah lapak ini.']);
    }
    $profileFields = [
        'name', 'owner', 'phone', 'address', 'district', 'open_time', 'close_time',
        'accepted_categories', 'is_open',
    ];
    $adminFields = [
        ...$profileFields, 'user_id', 'distance_km', 'rating', 'transaction_count',
        'is_verified', 'review_note', 'ktp_image', 'shop_image',
    ];
    $allowed = $isAdmin ? $adminFields : $profileFields;
    if (!$isAdmin) {
        foreach (array_diff(array_keys($body), $allowed) as $forbidden) {
            if ($forbidden !== 'id' && $forbidden !== 'user_email') {
                respond(403, ['success' => false, 'message' => 'Perubahan ini hanya dapat dilakukan admin.']);
            }
        }
    }
    $values = array_intersect_key($body, array_flip($allowed));
    if (isset($values['name']) && trim((string)$values['name']) === '') {
        respond(422, ['success' => false, 'message' => 'Nama lapak wajib diisi.']);
    }
    if (isset($values['accepted_categories'])) {
        if (!is_array($values['accepted_categories'])) {
            respond(422, ['success' => false, 'message' => 'Kategori lapak tidak valid.']);
        }
        $values['accepted_categories'] = json_encode($values['accepted_categories'], JSON_UNESCAPED_UNICODE);
    }
    if (isset($values['is_open'])) {
        $open = filter_var($values['is_open'], FILTER_VALIDATE_BOOL, FILTER_NULL_ON_FAILURE);
        if ($open === null) respond(422, ['success' => false, 'message' => 'Status operasional lapak tidak valid.']);
        $values['is_open'] = (int)$open;
    }
    if ($isAdmin && array_key_exists('is_verified', $values)) {
        $verified = filter_var($values['is_verified'], FILTER_VALIDATE_BOOL, FILTER_NULL_ON_FAILURE);
        if ($verified === null) respond(422, ['success' => false, 'message' => 'Status verifikasi tidak valid.']);
        $values['is_verified'] = (int)$verified;
        if ($verified === false && trim((string)($values['review_note'] ?? $before['review_note'])) === '') {
            respond(422, ['success' => false, 'message' => 'Catatan wajib diisi saat menolak verifikasi.']);
        }
    }
    if (!$values) respond(422, ['success' => false, 'message' => 'Tidak ada perubahan untuk disimpan.']);

    $pdo->beginTransaction();
    update_row($pdo, 'collectors', $id, $values);
    if ($isAdmin && (array_key_exists('is_verified', $values) || array_key_exists('user_id', $values))) {
        $collectorOwnerId = (int)($values['user_id'] ?? $before['user_id']);
        $verification = (int)($values['is_verified'] ?? $before['is_verified']);
        $reviewNote = trim((string)($values['review_note'] ?? $before['review_note']));
        $status = $verification === 1
            ? 'active'
            : ($reviewNote !== '' ? 'inactive' : 'pending');
        $userUpdate = $pdo->prepare('UPDATE users SET status = ? WHERE id = ?');
        $userUpdate->execute([$status, $collectorOwnerId]);
    }
    $pdo->commit();
    $select->execute([$id]);
    respond(200, ['success' => true, 'data' => json_row($select->fetch(), ['accepted_categories'])]);
}

function handle_address_put(PDO $pdo, int $id, array $user, array $body): never
{
    $select = $pdo->prepare('SELECT * FROM addresses WHERE id = ?');
    $select->execute([$id]);
    $before = $select->fetch();
    if (!$before) respond(404, ['success' => false, 'message' => 'Alamat tidak ditemukan.']);
    if ($user['role'] !== 'admin' && (int)$before['user_id'] !== (int)$user['id']) {
        respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah alamat ini.']);
    }
    if (isset($body['user_id']) && (int)$body['user_id'] !== (int)$before['user_id']) {
        respond(403, ['success' => false, 'message' => 'Pemilik alamat tidak dapat diubah.']);
    }
    $values = validate_address($body, true);
    $userId = (int)$before['user_id'];
    $pdo->beginTransaction();
    $lockUser = $pdo->prepare('SELECT id FROM users WHERE id = ? FOR UPDATE');
    $lockUser->execute([$userId]);
    if (!$lockUser->fetch()) {
        $pdo->rollBack();
        respond(422, ['success' => false, 'message' => 'Akun pemilik alamat tidak ditemukan.']);
    }
    if (($values['is_primary'] ?? 0) === 1) {
        $clear = $pdo->prepare('UPDATE addresses SET is_primary = 0 WHERE user_id = ?');
        $clear->execute([$userId]);
    }
    update_row($pdo, 'addresses', $id, $values);
    $pdo->commit();
    $select->execute([$id]);
    respond(200, ['success' => true, 'data' => $select->fetch()]);
}

function handle_collector_price_put(PDO $pdo, int $id, array $user, array $body): never
{
    $select = $pdo->prepare('SELECT * FROM collector_prices WHERE id = ?');
    $select->execute([$id]);
    $before = $select->fetch();
    if (!$before) respond(404, ['success' => false, 'message' => 'Harga lapak tidak ditemukan.']);
    if ($user['role'] !== 'admin') {
        $collector = require_verified_collector($pdo, $user);
        if ((int)$before['collector_id'] !== (int)$collector['id']) {
            respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah harga lapak ini.']);
        }
        if (isset($body['collector_id']) && (int)$body['collector_id'] !== (int)$collector['id']) {
            respond(403, ['success' => false, 'message' => 'Harga tidak dapat dipindahkan ke lapak lain.']);
        }
    }
    $values = [];
    if (isset($body['price'])) {
        $values['price'] = require_positive_int($body['price'], 'Harga pengepul harus lebih besar dari nol.');
    }
    if ($user['role'] === 'admin') {
        foreach (['collector_id', 'material_id'] as $field) {
            if (isset($body[$field])) {
                $values[$field] = require_positive_int($body[$field], 'Data harga lapak tidak valid.');
            }
        }
    }
    update_row($pdo, 'collector_prices', $id, $values);
    $select->execute([$id]);
    respond(200, ['success' => true, 'data' => $select->fetch()]);
}

function handle_topup_put(PDO $pdo, int $id, array $body): never
{
    $select = $pdo->prepare('SELECT * FROM topups WHERE id = ?');
    $select->execute([$id]);
    if (!$select->fetch()) respond(404, ['success' => false, 'message' => 'Top-up tidak ditemukan.']);
    $values = [];
    if (isset($body['status'])) {
        if (!in_array($body['status'], ['menunggu', 'disetujui', 'ditolak'], true)) {
            respond(422, ['success' => false, 'message' => 'Status top-up tidak valid.']);
        }
        $values['status'] = $body['status'];
    }
    if (isset($body['note'])) $values['note'] = trim((string)$body['note']);
    if (($values['status'] ?? '') === 'ditolak' && trim((string)($values['note'] ?? '')) === '') {
        respond(422, ['success' => false, 'message' => 'Catatan wajib diisi saat menolak top-up.']);
    }
    update_row($pdo, 'topups', $id, $values);
    $select->execute([$id]);
    respond(200, ['success' => true, 'data' => $select->fetch()]);
}

function handle_pickup_edit(PDO $pdo, int $id, array $user, array $body): never
{
    require_role($user, 'warga');
    $pdo->beginTransaction();
    $select = $pdo->prepare('SELECT * FROM pickup_requests WHERE id = ? FOR UPDATE');
    $select->execute([$id]);
    $request = $select->fetch();
    if (!$request) {
        $pdo->rollBack();
        respond(404, ['success' => false, 'message' => 'Permintaan tidak ditemukan.']);
    }
    if ((int)$request['user_id'] !== (int)$user['id']) {
        $pdo->rollBack();
        respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah permintaan ini.']);
    }
    if (!in_array($request['status'], ['menunggu', 'dijadwalkan'], true)) {
        $pdo->rollBack();
        respond(409, ['success' => false, 'message' => 'Permintaan tidak dapat diubah pada status ini.']);
    }
    if (isset($body['status']) && $body['status'] !== $request['status']) {
        $pdo->rollBack();
        respond(409, ['success' => false, 'message' => 'Status hanya dapat diubah melalui aksi permintaan.']);
    }

    $values = [];
    if (array_key_exists('pickup_date', $body)) $values['pickup_date'] = valid_pickup_date($body['pickup_date']);
    if (array_key_exists('time_slot', $body)) {
        $values['time_slot'] = require_nonempty_string($body, 'time_slot', 'Waktu penjemputan wajib dipilih.');
    }
    if (array_key_exists('notes', $body)) $values['notes'] = (string)$body['notes'];
    $items = json_decode($request['items'], true);
    if (array_key_exists('items', $body)) {
        if (!is_array($body['items']) || count($body['items']) !== count($items) || !$items) {
            $pdo->rollBack();
            respond(422, ['success' => false, 'message' => 'Jenis barang tidak dapat diubah.']);
        }
        $estimatedWeight = 0.0;
        $estimatedTotal = 0;
        foreach ($items as $index => &$item) {
            $input = $body['items'][$index] ?? null;
            if (!is_array($input)
                || (int)($input['material_id'] ?? 0) !== (int)($item['material_id'] ?? 0)) {
                $pdo->rollBack();
                respond(422, ['success' => false, 'message' => 'Jenis barang dan harga yang dikunci tidak dapat diubah.']);
            }
            $weight = positive_weight($input['weight_kg'] ?? null, 'Berat estimasi setiap barang harus lebih besar dari nol.');
            $item['weight_kg'] = $weight;
            $estimatedWeight += $weight;
            $estimatedTotal += (int)round($weight * (int)$item['price']);
        }
        unset($item);
        if ($estimatedWeight < 1) {
            $pdo->rollBack();
            respond(422, ['success' => false, 'message' => 'Total berat estimasi minimal 1 kg.']);
        }
        $values['items'] = json_encode($items, JSON_UNESCAPED_UNICODE);
        $values['estimated_weight'] = round($estimatedWeight, 2);
        $values['estimated_total'] = $estimatedTotal;
    }
    if (!$values) {
        $pdo->rollBack();
        respond(422, ['success' => false, 'message' => 'Tidak ada perubahan untuk disimpan.']);
    }
    update_row($pdo, 'pickup_requests', $id, $values);
    $pdo->commit();
    respond(200, ['success' => true, 'data' => fetch_pickup($pdo, $id)]);
}

function handle_put(PDO $pdo, string $resource, int $id, array $user, array $body): never
{
    if ($resource === 'users') {
        handle_user_put($pdo, $id, $user, $body);
    }
    if ($resource === 'materials') {
        require_role($user, 'admin');
        handle_material_put($pdo, $id, $body);
    }
    if ($resource === 'collectors') {
        handle_collector_put($pdo, $id, $user, $body);
    }
    if ($resource === 'addresses') handle_address_put($pdo, $id, $user, $body);
    if ($resource === 'collector_prices') handle_collector_price_put($pdo, $id, $user, $body);
    if ($resource === 'pickup_requests') handle_pickup_edit($pdo, $id, $user, $body);
    if ($resource === 'topups') {
        require_role($user, 'admin');
        handle_topup_put($pdo, $id, $body);
    }
    if ($resource === 'disputes') {
        require_role($user, 'admin');
        if (($body['resolve_dispute'] ?? false) !== true) {
            respond(403, ['success' => false, 'message' => 'Sengketa hanya dapat diubah melalui keputusan admin.']);
        }
        handle_resolve_dispute($pdo, $id, $body);
    }
    respond(403, ['success' => false, 'message' => 'Resource ini hanya dapat diubah melalui aksi khusus.']);
}

function handle_pickup_create(
    PDO $pdo,
    array $user,
    array $body,
    array &$uploadedImagePaths,
): never {
    require_role($user, 'warga');
    $pickupDate = valid_pickup_date($body['pickup_date'] ?? null);
    $timeSlot = require_nonempty_string($body, 'time_slot', 'Waktu penjemputan wajib dipilih.');
    $address = $body['address'] ?? null;
    if (!is_array($address)
        || trim((string)($address['detail'] ?? '')) === ''
        || trim((string)($address['kelurahan'] ?? '')) === ''
        || trim((string)($address['kecamatan'] ?? '')) === '') {
        respond(422, ['success' => false, 'message' => 'Alamat lengkap termasuk kelurahan dan kecamatan wajib diisi.']);
    }
    if (!isset($body['items']) || !is_array($body['items']) || !$body['items']) {
        respond(422, ['success' => false, 'message' => 'Pilih setidaknya satu jenis barang.']);
    }

    $collectorId = null;
    $collector = null;
    if (isset($body['collector_id']) && (int)$body['collector_id'] > 0) {
        $check = $pdo->prepare(
            'SELECT id, is_verified, is_open FROM collectors WHERE id = ?'
        );
        $check->execute([(int)$body['collector_id']]);
        $collector = $check->fetch();
        if (!$collector || (int)$collector['is_verified'] !== 1 || (int)$collector['is_open'] !== 1) {
            respond(422, ['success' => false, 'message' => 'Pengepul tidak tersedia untuk menerima permintaan.']);
        }
        $collectorId = (int)$collector['id'];
    }

    $items = [];
    $estimatedWeight = 0.0;
    $estimatedTotal = 0;
    foreach ($body['items'] as $input) {
        if (!is_array($input)) {
            respond(422, ['success' => false, 'message' => 'Rincian barang tidak valid.']);
        }
        $materialId = require_positive_int($input['material_id'] ?? null, 'Jenis barang tidak valid.');
        $weight = positive_weight($input['weight_kg'] ?? null, 'Berat estimasi setiap barang harus lebih besar dari nol.');
        if ($collectorId === null) {
            $materialQuery = $pdo->prepare('SELECT id, name, emoji, index_price FROM materials WHERE id = ?');
            $materialQuery->execute([$materialId]);
        } else {
            $materialQuery = $pdo->prepare(
                'SELECT materials.id, materials.name, materials.emoji, '
                . 'COALESCE(collector_prices.price, materials.index_price) AS price '
                . 'FROM materials LEFT JOIN collector_prices '
                . 'ON collector_prices.material_id = materials.id AND collector_prices.collector_id = ? '
                . 'WHERE materials.id = ?'
            );
            $materialQuery->execute([$collectorId, $materialId]);
        }
        $material = $materialQuery->fetch();
        if (!$material) respond(422, ['success' => false, 'message' => 'Material tidak ditemukan.']);
        $price = $collectorId === null
            ? (int)$material['index_price']
            : (int)($material['price'] ?? 0);
        if ($price < 1) {
            respond(422, ['success' => false, 'message' => 'Harga material belum tersedia pada pengepul tersebut.']);
        }
        $items[] = [
            'material_id' => $materialId,
            'name' => $material['name'],
            'emoji' => $material['emoji'],
            'price' => $price,
            'weight_kg' => $weight,
            'actual_kg' => null,
        ];
        $estimatedWeight += $weight;
        $estimatedTotal += (int)round($weight * $price);
    }
    if ($estimatedWeight < 1) {
        respond(422, ['success' => false, 'message' => 'Total berat estimasi minimal 1 kg.']);
    }

    $code = trim((string)($body['code'] ?? ''));
    if ($code !== '' && strlen($code) > 32) {
        respond(422, ['success' => false, 'message' => 'Kode permintaan terlalu panjang.']);
    }
    $photoImage = (string)($body['photo_image'] ?? '');
    $temporaryCode = 'TMP-' . bin2hex(random_bytes(8));
    $pdo->beginTransaction();
    $id = insert_row($pdo, 'pickup_requests', [
        'code' => $code === '' ? $temporaryCode : $code,
        'user_id' => (int)$user['id'],
        'collector_id' => $collectorId,
        'status' => 'menunggu',
        'pickup_date' => $pickupDate,
        'time_slot' => $timeSlot,
        'address' => json_encode($address, JSON_UNESCAPED_UNICODE),
        'notes' => trim((string)($body['notes'] ?? '')),
        'cancel_reason' => '',
        'items' => json_encode($items, JSON_UNESCAPED_UNICODE),
        'estimated_weight' => round($estimatedWeight, 2),
        'estimated_total' => $estimatedTotal,
        'final_weight' => null,
        'final_total' => null,
        'photo_image' => $photoImage,
    ]);
    if ($code === '') {
        if ($id > 99999) {
            $pdo->rollBack();
            respond(409, ['success' => false, 'message' => 'Batas kode otomatis permintaan telah tercapai.']);
        }
        $code = 'RSK-' . str_pad((string)$id, 5, '0', STR_PAD_LEFT);
        $setCode = $pdo->prepare('UPDATE pickup_requests SET code = ? WHERE id = ?');
        $setCode->execute([$code, $id]);
    }
    $pdo->commit();
    $uploadedImagePaths = [];
    respond(201, ['success' => true, 'data' => fetch_pickup($pdo, $id)]);
}

function collector_balance(PDO $pdo, int $collectorId): int
{
    $statement = $pdo->prepare(
        "SELECT
            COALESCE((
                SELECT SUM(amount) FROM topups
                WHERE collector_id = ? AND status = 'disetujui'
            ), 0) -
            COALESCE((
                SELECT SUM(ROUND(COALESCE(final_total, estimated_total) * 0.05))
                FROM pickup_requests
                WHERE collector_id = ? AND status = 'selesai'
            ), 0) AS balance"
    );
    $statement->execute([$collectorId, $collectorId]);
    return (int)$statement->fetchColumn();
}

function handle_resolve_dispute(PDO $pdo, int $id, array $body): never
{
    $resolvedTotal = null;
    if (array_key_exists('resolved_total', $body)) {
        $resolvedTotal = filter_var($body['resolved_total'], FILTER_VALIDATE_INT);
        if ($resolvedTotal === false || $resolvedTotal < 0) {
            respond(422, ['success' => false, 'message' => 'Total penyelesaian tidak valid.']);
        }
    }
    $pdo->beginTransaction();
    $disputeQuery = $pdo->prepare('SELECT * FROM disputes WHERE id = ? FOR UPDATE');
    $disputeQuery->execute([$id]);
    $dispute = $disputeQuery->fetch();
    if (!$dispute) {
        $pdo->rollBack();
        respond(404, ['success' => false, 'message' => 'Sengketa tidak ditemukan.']);
    }
    if ($dispute['status'] !== 'menunggu') {
        $pdo->rollBack();
        respond(409, ['success' => false, 'message' => 'Sengketa sudah diputuskan.']);
    }
    $requestQuery = $pdo->prepare('SELECT status FROM pickup_requests WHERE id = ? FOR UPDATE');
    $requestQuery->execute([$dispute['request_id']]);
    $request = $requestQuery->fetch();
    if (!$request || $request['status'] !== 'ditimbang') {
        $pdo->rollBack();
        respond(409, ['success' => false, 'message' => 'Permintaan tidak lagi menunggu keputusan sengketa.']);
    }
    if ($resolvedTotal !== null) {
        $updateTotal = $pdo->prepare('UPDATE pickup_requests SET final_total = ? WHERE id = ?');
        $updateTotal->execute([$resolvedTotal, $dispute['request_id']]);
    }
    $values = [
        'resolution' => trim((string)($body['resolution'] ?? 'Selesai diputuskan admin.')),
        'penalty' => (int)(filter_var($body['penalty'] ?? false, FILTER_VALIDATE_BOOL)),
        'status' => 'selesai',
    ];
    if (array_key_exists('collector_note', $body)) {
        $values['collector_note'] = trim((string)$body['collector_note']);
    }
    update_row($pdo, 'disputes', $id, $values);
    $pdo->commit();
    $disputeQuery->execute([$id]);
    respond(200, ['success' => true, 'data' => $disputeQuery->fetch()]);
}

function handle_pickup_action(PDO $pdo, int $id, string $action, array $user, array $body): never
{
    $collectorId = 0;
    if ($action === 'accept' || $action === 'reject' || $action === 'pickup' || $action === 'weigh') {
        $collector = $action === 'accept' || $action === 'pickup' || $action === 'weigh'
            ? require_verified_collector($pdo, $user)
            : current_collector($pdo, $user);
        $collectorId = (int)$collector['id'];
    }
    if ($action === 'cancel' || $action === 'confirm' || $action === 'dispute') {
        require_role($user, 'warga');
    }

    if ($action === 'dispute') {
        $complaint = require_nonempty_string($body, 'complaint', 'Alasan sengketa wajib diisi.');
        $pdo->beginTransaction();
        $lock = $pdo->prepare('SELECT user_id, status FROM pickup_requests WHERE id = ? FOR UPDATE');
        $lock->execute([$id]);
        $request = $lock->fetch();
        if (!$request) {
            $pdo->rollBack();
            respond(404, ['success' => false, 'message' => 'Permintaan tidak ditemukan.']);
        }
        if ((int)$request['user_id'] !== (int)$user['id']) {
            $pdo->rollBack();
            respond(403, ['success' => false, 'message' => 'Tidak berhak mengajukan sengketa untuk permintaan ini.']);
        }
        if ($request['status'] !== 'ditimbang') {
            $pdo->rollBack();
            respond(409, ['success' => false, 'message' => 'Sengketa hanya dapat diajukan saat menunggu konfirmasi timbang.']);
        }
        $existing = $pdo->prepare("SELECT id FROM disputes WHERE request_id = ? AND status = 'menunggu' LIMIT 1");
        $existing->execute([$id]);
        if ($existing->fetch()) {
            $pdo->rollBack();
            respond(409, ['success' => false, 'message' => 'Permintaan ini sudah memiliki sengketa yang menunggu.']);
        }
        $disputeId = insert_row($pdo, 'disputes', [
            'code' => 'TMP-' . bin2hex(random_bytes(8)),
            'request_id' => $id,
            'complaint' => $complaint,
            'collector_note' => '',
            'resolution' => '',
            'penalty' => 0,
            'status' => 'menunggu',
        ]);
        $code = 'SKT-' . str_pad((string)$disputeId, 5, '0', STR_PAD_LEFT);
        $updateCode = $pdo->prepare('UPDATE disputes SET code = ? WHERE id = ?');
        $updateCode->execute([$code, $disputeId]);
        $pdo->commit();
        $statement = $pdo->prepare('SELECT * FROM disputes WHERE id = ?');
        $statement->execute([$disputeId]);
        respond(201, ['success' => true, 'data' => $statement->fetch()]);
    }

    if ($action === 'accept' || $action === 'reject' || $action === 'cancel'
        || $action === 'pickup' || $action === 'weigh' || $action === 'confirm') {
        $pdo->beginTransaction();
        $lock = $pdo->prepare('SELECT * FROM pickup_requests WHERE id = ? FOR UPDATE');
        $lock->execute([$id]);
        $request = $lock->fetch();
        if (!$request) {
            $pdo->rollBack();
            respond(404, ['success' => false, 'message' => 'Permintaan tidak ditemukan.']);
        }

        if ($action === 'accept') {
            if ($request['status'] !== 'menunggu') {
                $pdo->rollBack();
                respond(409, ['success' => false, 'message' => 'Permintaan sudah diambil atau tidak lagi tersedia.']);
            }
            if ($request['collector_id'] !== null && (int)$request['collector_id'] !== $collectorId) {
                $pdo->rollBack();
                respond(403, ['success' => false, 'message' => 'Permintaan ini ditujukan kepada pengepul lain.']);
            }
            if (collector_balance($pdo, $collectorId) < MINIMUM_COLLECTOR_DEPOSIT) {
                $pdo->rollBack();
                respond(409, ['success' => false, 'message' => 'Saldo deposit minimal Rp 50.000 untuk menerima permintaan.']);
            }
            $update = $pdo->prepare(
                "UPDATE pickup_requests SET collector_id = ?, status = 'dijadwalkan', scheduled_at = NOW() WHERE id = ?"
            );
            $update->execute([$collectorId, $id]);
        } elseif ($action === 'reject' || $action === 'cancel') {
            $reason = require_nonempty_string($body, 'reason', 'Alasan pembatalan wajib diisi.');
            if ($action === 'reject') {
                if ($request['collector_id'] === null || (int)$request['collector_id'] !== $collectorId) {
                    $pdo->rollBack();
                    respond(403, ['success' => false, 'message' => 'Tidak berhak menolak permintaan ini.']);
                }
                if ($request['status'] !== 'menunggu') {
                    $pdo->rollBack();
                    respond(409, ['success' => false, 'message' => 'Permintaan tidak lagi menunggu respons.']);
                }
                $cancelledBy = 'pengepul';
            } else {
                if ((int)$request['user_id'] !== (int)$user['id']) {
                    $pdo->rollBack();
                    respond(403, ['success' => false, 'message' => 'Tidak berhak membatalkan permintaan ini.']);
                }
                if (!in_array($request['status'], ['menunggu', 'dijadwalkan'], true)) {
                    $pdo->rollBack();
                    respond(409, ['success' => false, 'message' => 'Permintaan tidak dapat dibatalkan pada status ini.']);
                }
                $cancelledBy = 'warga';
            }
            $update = $pdo->prepare(
                "UPDATE pickup_requests SET status = 'dibatalkan', cancel_reason = ?, cancelled_by = ? WHERE id = ?"
            );
            $update->execute([$reason, $cancelledBy, $id]);
        } elseif ($action === 'pickup') {
            if ((int)$request['collector_id'] !== $collectorId) {
                $pdo->rollBack();
                respond(403, ['success' => false, 'message' => 'Tidak berhak menjemput permintaan ini.']);
            }
            if ($request['status'] !== 'dijadwalkan') {
                $pdo->rollBack();
                respond(409, ['success' => false, 'message' => 'Permintaan belum dijadwalkan untuk dijemput.']);
            }
            $update = $pdo->prepare(
                "UPDATE pickup_requests SET status = 'dijemput', picked_at = NOW() WHERE id = ?"
            );
            $update->execute([$id]);
        } elseif ($action === 'weigh') {
            if ((int)$request['collector_id'] !== $collectorId) {
                $pdo->rollBack();
                respond(403, ['success' => false, 'message' => 'Tidak berhak menimbang permintaan ini.']);
            }
            if ($request['status'] !== 'dijemput') {
                $pdo->rollBack();
                respond(409, ['success' => false, 'message' => 'Permintaan harus berstatus dijemput sebelum ditimbang.']);
            }
            if (!isset($body['items']) || !is_array($body['items'])) {
                $pdo->rollBack();
                respond(422, ['success' => false, 'message' => 'Rincian hasil timbang tidak valid.']);
            }
            $items = json_decode($request['items'], true);
            if (count($body['items']) !== count($items) || !$items) {
                $pdo->rollBack();
                respond(422, ['success' => false, 'message' => 'Hasil timbang harus mencakup semua jenis barang.']);
            }
            $inputs = [];
            foreach ($body['items'] as $input) {
                if (!is_array($input)) {
                    $pdo->rollBack();
                    respond(422, ['success' => false, 'message' => 'Rincian hasil timbang tidak valid.']);
                }
                $materialId = require_positive_int($input['material_id'] ?? null, 'ID material hasil timbang tidak valid.');
                if (array_key_exists($materialId, $inputs)) {
                    $pdo->rollBack();
                    respond(422, ['success' => false, 'message' => 'Material hasil timbang tidak boleh berulang.']);
                }
                $inputs[$materialId] = positive_weight(
                    $input['actual_kg'] ?? null,
                    'Berat aktual tidak boleh negatif dan harus berupa angka.',
                    true,
                );
            }
            $actualWeight = 0.0;
            $finalTotal = 0;
            $positiveItemFound = false;
            foreach ($items as &$item) {
                $materialId = (int)($item['material_id'] ?? 0);
                if (!array_key_exists($materialId, $inputs)) {
                    $pdo->rollBack();
                    respond(422, ['success' => false, 'message' => 'Material hasil timbang tidak sesuai dengan permintaan.']);
                }
                $actual = $inputs[$materialId];
                $item['actual_kg'] = $actual;
                $actualWeight += $actual;
                $positiveItemFound = $positiveItemFound || $actual > 0;
                $finalTotal += (int)round($actual * (int)$item['price']);
            }
            unset($item);
            if (!$positiveItemFound) {
                $pdo->rollBack();
                respond(422, ['success' => false, 'message' => 'Setidaknya satu barang harus memiliki berat aktual lebih dari nol.']);
            }
            $update = $pdo->prepare(
                "UPDATE pickup_requests SET status = 'ditimbang', items = ?, final_weight = ?, final_total = ?, weighed_at = NOW() WHERE id = ?"
            );
            $update->execute([
                json_encode($items, JSON_UNESCAPED_UNICODE),
                round($actualWeight, 2),
                $finalTotal,
                $id,
            ]);
        } else {
            if ((int)$request['user_id'] !== (int)$user['id']) {
                $pdo->rollBack();
                respond(403, ['success' => false, 'message' => 'Tidak berhak mengonfirmasi permintaan ini.']);
            }
            if ($request['status'] === 'selesai') {
                $existing = $pdo->prepare('SELECT id FROM transactions WHERE request_id = ?');
                $existing->execute([$id]);
                if ($existing->fetch()) {
                    $pdo->commit();
                    respond(200, ['success' => true, 'data' => fetch_pickup($pdo, $id)]);
                }
            }
            if ($request['status'] !== 'ditimbang' || $request['final_total'] === null
                || $request['final_weight'] === null || $request['collector_id'] === null) {
                $pdo->rollBack();
                respond(409, ['success' => false, 'message' => 'Permintaan belum siap dikonfirmasi.']);
            }
            $update = $pdo->prepare(
                "UPDATE pickup_requests SET status = 'selesai', completed_at = NOW() WHERE id = ?"
            );
            $update->execute([$id]);
            $commission = (int)round((int)$request['final_total'] * 0.05);
            $transactionInsert = $pdo->prepare(
                "INSERT INTO transactions (request_id, status, final_weight, final_total, commission, details) "
                . "VALUES (?, 'selesai', ?, ?, ?, ?)"
            );
            $transactionInsert->execute([
                $id,
                $request['final_weight'],
                $request['final_total'],
                $commission,
                json_encode(['items' => json_decode($request['items'], true)], JSON_UNESCAPED_UNICODE),
            ]);
            $collectorUpdate = $pdo->prepare(
                'UPDATE collectors SET transaction_count = transaction_count + 1 WHERE id = ?'
            );
            $collectorUpdate->execute([$request['collector_id']]);
        }
        $pdo->commit();
        respond(200, ['success' => true, 'data' => fetch_pickup($pdo, $id)]);
    }

    respond(404, ['success' => false, 'message' => 'Aksi permintaan tidak dikenal.']);
}

function handle_user_deactivate(PDO $pdo, int $id, array $user, array $body): never
{
    if ((int)$user['id'] !== $id) {
        respond(403, ['success' => false, 'message' => 'Hanya pemilik akun yang dapat menonaktifkannya.']);
    }
    $password = (string)($body['password'] ?? '');
    if ($password === '') {
        respond(422, ['success' => false, 'message' => 'Kata sandi wajib diisi untuk menonaktifkan akun.']);
    }
    if (!password_verify($password, $user['password_hash'])) {
        respond(422, ['success' => false, 'message' => 'Kata sandi tidak sesuai.']);
    }
    $update = $pdo->prepare("UPDATE users SET status = 'inactive' WHERE id = ?");
    $update->execute([$id]);
    respond(200, ['success' => true, 'data' => ['id' => $id, 'status' => 'inactive']]);
}

function handle_delete(PDO $pdo, string $resource, int $id, array $user): never
{
    if ($resource === 'transactions' || $resource === 'material_price_history') {
        respond(403, ['success' => false, 'message' => 'Data ini hanya dapat dihapus melalui proses internal.']);
    }
    if ($resource === 'collectors') {
        handle_collector_delete($pdo, $id, $user);
    }
    if ($resource === 'users' || $resource === 'materials'
        || $resource === 'topups' || $resource === 'disputes') {
        require_role($user, 'admin');
    }

    $addressTransaction = $resource === 'addresses';
    if ($addressTransaction) {
        $pdo->beginTransaction();
        $select = $pdo->prepare(
            'SELECT addresses.user_id, addresses.is_primary FROM addresses '
            . 'JOIN users ON users.id = addresses.user_id WHERE addresses.id = ? FOR UPDATE'
        );
        $select->execute([$id]);
        $address = $select->fetch();
        if (!$address) respond(404, ['success' => false, 'message' => 'Alamat tidak ditemukan.']);
        if ($user['role'] !== 'admin' && (int)$address['user_id'] !== (int)$user['id']) {
            respond(403, ['success' => false, 'message' => 'Tidak berhak menghapus alamat ini.']);
        }
        if ((int)$address['is_primary'] === 1) {
            $count = $pdo->prepare('SELECT COUNT(*) FROM addresses WHERE user_id = ?');
            $count->execute([$address['user_id']]);
            if ((int)$count->fetchColumn() > 1) {
                respond(422, ['success' => false, 'message' => 'Alamat utama tidak dapat dihapus sebelum alamat lain dijadikan utama.']);
            }
        }
    } elseif ($resource === 'collector_prices' && $user['role'] !== 'admin') {
        $collector = require_verified_collector($pdo, $user);
        $owner = $pdo->prepare('SELECT collector_id FROM collector_prices WHERE id = ?');
        $owner->execute([$id]);
        $ownerId = $owner->fetchColumn();
        if ($ownerId === false) respond(404, ['success' => false, 'message' => 'Harga lapak tidak ditemukan.']);
        if ((int)$ownerId !== (int)$collector['id']) {
            respond(403, ['success' => false, 'message' => 'Tidak berhak menghapus harga lapak ini.']);
        }
    } elseif ($resource === 'pickup_requests') {
        if ($user['role'] !== 'admin') {
            $select = $pdo->prepare('SELECT user_id, status FROM pickup_requests WHERE id = ?');
            $select->execute([$id]);
            $request = $select->fetch();
            if (!$request) respond(404, ['success' => false, 'message' => 'Permintaan tidak ditemukan.']);
            if ((int)$request['user_id'] !== (int)$user['id']) {
                respond(403, ['success' => false, 'message' => 'Tidak berhak menghapus permintaan ini.']);
            }
            if (!in_array($request['status'], ['selesai', 'dibatalkan'], true)) {
                respond(409, ['success' => false, 'message' => 'Hanya permintaan selesai atau dibatalkan yang dapat dihapus.']);
            }
        }
    } elseif (!in_array($resource, [
        'users', 'materials', 'collectors', 'collector_prices',
        'pickup_requests', 'topups', 'disputes',
    ], true)) {
        respond(404, ['success' => false, 'message' => 'Resource tidak dikenal.']);
    }

    $statement = $pdo->prepare("DELETE FROM `{$resource}` WHERE id = ?");
    $statement->execute([$id]);
    if (!$statement->rowCount()) respond(404, ['success' => false, 'message' => 'Data tidak ditemukan.']);
    if ($addressTransaction) $pdo->commit();
    respond(200, ['success' => true, 'data' => ['id' => $id]]);
}

function handle_collector_delete(PDO $pdo, int $id, array $user): never
{
    $pdo->beginTransaction();
    $collectorQuery = $pdo->prepare('SELECT user_id FROM collectors WHERE id = ? FOR UPDATE');
    $collectorQuery->execute([$id]);
    $collector = $collectorQuery->fetch();
    if (!$collector) respond(404, ['success' => false, 'message' => 'Lapak tidak ditemukan.']);
    if ($user['role'] !== 'admin' && (int)$collector['user_id'] !== (int)$user['id']) {
        respond(403, ['success' => false, 'message' => 'Tidak berhak menghapus lapak ini.']);
    }

    $historyQuery = $pdo->prepare(
        'SELECT EXISTS(SELECT 1 FROM pickup_requests WHERE collector_id = ?) '
        . 'OR EXISTS(SELECT 1 FROM topups WHERE collector_id = ?)'
    );
    $historyQuery->execute([$id, $id]);
    if ((int)$historyQuery->fetchColumn() === 1) {
        respond(409, [
            'success' => false,
            'message' => 'Lapak tidak bisa dihapus karena sudah punya permintaan atau top-up. Tutup lapak saja.',
        ]);
    }

    $delete = $pdo->prepare('DELETE FROM collectors WHERE id = ?');
    $delete->execute([$id]);
    if (!$delete->rowCount()) respond(404, ['success' => false, 'message' => 'Lapak tidak ditemukan.']);
    $pdo->commit();
    respond(200, ['success' => true, 'data' => ['id' => $id]]);
}

function handle_media_upload(PDO $pdo, array $user, array &$uploadedImagePaths): never
{
    $action = $_GET['action'] ?? '';
    $id = input_id();
    if ($id === null) respond(422, ['success' => false, 'message' => 'ID pemilik foto tidak valid.']);
    if ($action === 'update_avatar') {
        $target = $pdo->prepare('SELECT avatar_image FROM users WHERE id = ?');
        $target->execute([$id]);
        $oldPath = $target->fetchColumn();
        if ($oldPath === false) respond(404, ['success' => false, 'message' => 'Akun tidak ditemukan.']);
        if ($user['role'] !== 'admin' && $id !== (int)$user['id']) {
            respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah foto akun ini.']);
        }
        $newPath = store_private_image($_FILES['image'] ?? [], 'user_avatars', 5 * 1024 * 1024);
        $uploadedImagePaths[] = $newPath;
        $update = $pdo->prepare('UPDATE users SET avatar_image = ? WHERE id = ?');
        $update->execute([$newPath, $id]);
    } elseif (in_array($action, ['update_shop', 'update_ktp'], true)) {
        $column = $action === 'update_shop' ? 'shop_image' : 'ktp_image';
        $folder = $action === 'update_shop' ? 'collector_shops' : 'collector_ktp';
        $target = $pdo->prepare("SELECT user_id, `{$column}` FROM collectors WHERE id = ?");
        $target->execute([$id]);
        $collector = $target->fetch();
        if (!$collector) respond(404, ['success' => false, 'message' => 'Lapak tidak ditemukan.']);
        if ($user['role'] !== 'admin' && (int)$collector['user_id'] !== (int)$user['id']) {
            respond(403, ['success' => false, 'message' => 'Tidak berhak mengubah foto lapak ini.']);
        }
        $oldPath = $collector[$column];
        $newPath = store_private_image($_FILES['image'] ?? [], $folder, 5 * 1024 * 1024);
        $uploadedImagePaths[] = $newPath;
        $update = $pdo->prepare("UPDATE collectors SET `{$column}` = ? WHERE id = ?");
        $update->execute([$newPath, $id]);
    } else {
        respond(404, ['success' => false, 'message' => 'Jenis unggahan tidak dikenal.']);
    }
    $uploadedImagePaths = [];
    if (is_string($oldPath) && $oldPath !== '') cleanup_uploaded_images([$oldPath]);
    respond(200, ['success' => true, 'data' => ['image_path' => $newPath]]);
}

function handle_register_collector(PDO $pdo, array &$uploadedImagePaths): never
{
    $body = json_decode($_POST['payload'] ?? '', true);
    if (!is_array($body)) {
        respond(422, ['success' => false, 'message' => 'Data pendaftaran tidak valid.']);
    }
    foreach (['name', 'email', 'phone', 'password', 'shop_name', 'shop_address', 'district'] as $field) {
        if (trim((string)($body[$field] ?? '')) === '') {
            respond(422, ['success' => false, 'message' => 'Lengkapi semua data pendaftaran.']);
        }
    }
    if (strlen((string)$body['password']) < 8) {
        respond(422, ['success' => false, 'message' => 'Kata sandi minimal 8 karakter.']);
    }
    $email = strtolower(trim((string)$body['email']));
    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        respond(422, ['success' => false, 'message' => 'Alamat email tidak valid.']);
    }
    $categories = $body['accepted_categories'] ?? [];
    if (!is_array($categories)) {
        respond(422, ['success' => false, 'message' => 'Kategori lapak tidak valid.']);
    }
    $ktpPath = store_private_image($_FILES['ktp_image'] ?? [], 'collector_ktp', 5 * 1024 * 1024);
    $uploadedImagePaths[] = $ktpPath;
    $shopPath = store_private_image($_FILES['shop_image'] ?? [], 'collector_shops', 5 * 1024 * 1024);
    $uploadedImagePaths[] = $shopPath;
    $pdo->beginTransaction();
    $insertUser = $pdo->prepare(
        "INSERT INTO users (name, email, phone, role, status, password_hash) "
        . "VALUES (?, ?, ?, 'pengepul', 'pending', ?)"
    );
    $insertUser->execute([
        trim((string)$body['name']),
        $email,
        trim((string)$body['phone']),
        password_hash((string)$body['password'], PASSWORD_DEFAULT),
    ]);
    $newUserId = (int)$pdo->lastInsertId();
    $insertCollector = $pdo->prepare(
        'INSERT INTO collectors (user_id, name, owner, phone, address, district, '
        . 'open_time, close_time, accepted_categories, is_open, is_verified, '
        . 'review_note, ktp_image, shop_image) '
        . 'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 0, \'\', ?, ?)'
    );
    $insertCollector->execute([
        $newUserId,
        trim((string)$body['shop_name']),
        trim((string)$body['name']),
        trim((string)$body['phone']),
        trim((string)$body['shop_address']),
        trim((string)$body['district']),
        '07.00',
        '17.00',
        json_encode(array_values($categories), JSON_UNESCAPED_UNICODE),
        $ktpPath,
        $shopPath,
    ]);
    $userQuery = $pdo->prepare('SELECT * FROM users WHERE id = ?');
    $userQuery->execute([$newUserId]);
    $newUser = $userQuery->fetch();
    $newUser['session_token'] = issue_session_token($newUser);
    $pdo->commit();
    $uploadedImagePaths = [];
    respond(201, ['success' => true, 'data' => public_user($newUser)]);
}

function handle_login(PDO $pdo, array $body): never
{
    $email = strtolower(trim((string)($body['email'] ?? '')));
    $statement = $pdo->prepare('SELECT * FROM users WHERE email = ? LIMIT 1');
    $statement->execute([$email]);
    $user = $statement->fetch();
    if (!$user || !password_verify((string)($body['password'] ?? ''), $user['password_hash'])) {
        respond(401, ['success' => false, 'message' => 'Email atau kata sandi salah.']);
    }
    if ($user['status'] === 'inactive') {
        respond(401, ['success' => false, 'message' => 'Akun ini sudah dinonaktifkan.']);
    }
    if ($user['status'] === 'pending') {
        $pendingCollector = $pdo->prepare(
            'SELECT 1 FROM collectors WHERE user_id = ? AND is_verified = 0'
        );
        $pendingCollector->execute([$user['id']]);
        if ($user['role'] !== 'pengepul' || !$pendingCollector->fetchColumn()) {
            respond(401, ['success' => false, 'message' => 'Akun belum aktif. Hubungi admin untuk bantuan.']);
        }
    }
    $user['session_token'] = issue_session_token($user);
    respond(200, ['success' => true, 'data' => public_user($user)]);
}

function handle_api_request(PDO $pdo, array &$uploadedImagePaths): never
{
    $method = $_SERVER['REQUEST_METHOD'];
    $resource = (string)($_GET['resource'] ?? '');
    $action = (string)($_GET['action'] ?? '');
    $id = input_id();

    if ($resource === 'auth') {
        if ($method !== 'POST') {
            header('Allow: POST');
            respond(405, ['success' => false, 'message' => 'Metode HTTP tidak diizinkan.']);
        }
        if ($action === 'logout') {
            destroy_authenticated_session();
            respond(200, ['success' => true, 'data' => ['logged_out' => true]]);
        }
        if ($action === 'login') handle_login($pdo, read_body());
        if ($action === 'register_collector') handle_register_collector($pdo, $uploadedImagePaths);
        respond(404, ['success' => false, 'message' => 'Aksi autentikasi tidak dikenal.']);
    }
    if ($resource === 'private_media' && $method === 'GET') send_private_image($pdo);
    if ($resource === 'media' && $method === 'POST') {
        handle_media_upload($pdo, require_auth($pdo), $uploadedImagePaths);
    }
    if (!in_array($resource, [
        'users', 'addresses', 'materials', 'material_price_history', 'collectors',
        'collector_prices', 'pickup_requests', 'transactions', 'topups', 'disputes', 'stats',
    ], true)) {
        respond(404, ['success' => false, 'message' => 'Resource tidak dikenal.']);
    }
    if ($resource === 'stats') {
        if ($method !== 'GET') respond(403, ['success' => false, 'message' => 'Statistik hanya dapat dibaca.']);
        handle_stats($pdo);
    }

    $publicGet = $method === 'GET' && in_array(
        $resource,
        ['materials', 'material_price_history', 'collectors', 'collector_prices'],
        true,
    );
    $publicRegistration = $resource === 'users' && $method === 'POST' && $action === '';
    $user = $publicGet ? current_user($pdo) : null;
    if (!$publicGet && !$publicRegistration) $user = require_auth($pdo);

    if ($resource === 'collectors' && $method === 'GET' && $action === 'metrics') {
        if ($id === null) {
            respond(422, ['success' => false, 'message' => 'ID lapak tidak valid.']);
        }
        handle_collector_metrics($pdo, $id, $user);
    }

    if ($resource === 'users' && $method === 'POST' && $action === 'deactivate') {
        if ($id === null) respond(422, ['success' => false, 'message' => 'ID akun tidak valid.']);
        handle_user_deactivate($pdo, $id, $user, read_body());
    }
    if ($resource === 'pickup_requests' && $method === 'POST' && $action !== '') {
        if ($id === null) respond(422, ['success' => false, 'message' => 'ID permintaan tidak valid.']);
        if ($action === 'resolve') {
            require_role($user, 'admin');
            respond(404, ['success' => false, 'message' => 'Gunakan resource sengketa untuk memutuskan sengketa.']);
        }
        handle_pickup_action($pdo, $id, $action, $user, read_body());
    }
    if ($resource === 'disputes' && $method === 'POST' && $action === 'resolve') {
        if ($id === null) respond(422, ['success' => false, 'message' => 'ID sengketa tidak valid.']);
        require_role($user, 'admin');
        handle_resolve_dispute($pdo, $id, read_body());
    }

    if ($method === 'GET') handle_get($pdo, $resource, $user, $id);
    if ($method === 'POST') {
        if ($resource === 'pickup_requests') {
            if (str_contains(strtolower($_SERVER['CONTENT_TYPE'] ?? ''), 'multipart/form-data')) {
                $body = json_decode($_POST['payload'] ?? '', true);
                if (!is_array($body)) respond(422, ['success' => false, 'message' => 'Data permintaan tidak valid.']);
                if (isset($_FILES['photo_image'])) {
                    $body['photo_image'] = store_private_image(
                        $_FILES['photo_image'],
                        'pickup_requests',
                        5 * 1024 * 1024,
                    );
                    $uploadedImagePaths[] = $body['photo_image'];
                }
            } else {
                $body = read_body();
            }
            handle_pickup_create($pdo, $user, $body, $uploadedImagePaths);
        }
        if ($resource === 'topups' && str_contains(strtolower($_SERVER['CONTENT_TYPE'] ?? ''), 'multipart/form-data')) {
            $body = $_POST;
        } else {
            $body = read_body();
        }
        handle_post($pdo, $resource, $user ?? [], $body, $uploadedImagePaths);
    }
    if ($method === 'PUT') {
        if ($id === null) respond(422, ['success' => false, 'message' => 'ID wajib diisi.']);
        handle_put($pdo, $resource, $id, $user, read_body());
    }
    if ($method === 'DELETE') {
        if ($id === null) respond(422, ['success' => false, 'message' => 'ID wajib diisi.']);
        handle_delete($pdo, $resource, $id, $user);
    }
    header('Allow: GET, POST, PUT, DELETE, OPTIONS');
    respond(405, ['success' => false, 'message' => 'Metode HTTP tidak diizinkan.']);
}

$uploadedImagePaths = [];

try {
    $pdo = database_connection();
    ensure_schema_v2($pdo);
    handle_api_request($pdo, $uploadedImagePaths);
} catch (PDOException $error) {
    rollback_api_transaction($pdo ?? null);
    cleanup_uploaded_images($uploadedImagePaths);
    error_log($error->getMessage());
    if ($error->getCode() === '23000') {
        respond(409, ['success' => false, 'message' => 'Data bertabrakan dengan data yang sudah ada.']);
    }
    respond(500, ['success' => false, 'message' => 'Kesalahan database. Periksa skema dan konfigurasi koneksi.']);
} catch (Throwable $error) {
    rollback_api_transaction($pdo ?? null);
    cleanup_uploaded_images($uploadedImagePaths);
    error_log($error->getMessage());
    respond(500, ['success' => false, 'message' => 'Kesalahan server.']);
}
