<?php
declare(strict_types=1);

require_once __DIR__ . '/config.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

const MINIMUM_COLLECTOR_DEPOSIT = 50000;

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

function authenticated_user_id(): ?int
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
    if (session_status() === PHP_SESSION_ACTIVE) session_write_close();
    session_id($matches[1]);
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

function send_private_image(PDO $pdo): never
{
    $userId = authenticated_user_id();
    if ($userId === null) {
        respond(401, ['success' => false, 'message' => 'Sesi tidak valid atau telah berakhir.']);
    }
    $userQuery = $pdo->prepare('SELECT role FROM users WHERE id = ?');
    $userQuery->execute([$userId]);
    $role = $userQuery->fetchColumn();
    if ($role === false) {
        respond(401, ['success' => false, 'message' => 'Akun tidak ditemukan.']);
    }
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

$uploadedImagePaths = [];

try {
    $pdo = database_connection();
    ensure_schema_v2($pdo);
    $method = $_SERVER['REQUEST_METHOD'];
    $resource = $_GET['resource'] ?? '';

    if ($resource === 'private_media' && $method === 'GET') {
        send_private_image($pdo);
    }

    if ($resource === 'media' && $method === 'POST') {
        $userId = authenticated_user_id();
        if ($userId === null) {
            respond(401, ['success' => false, 'message' => 'Silakan masuk kembali.']);
        }
        $actorQuery = $pdo->prepare('SELECT role FROM users WHERE id = ?');
        $actorQuery->execute([$userId]);
        $actorRole = $actorQuery->fetchColumn();
        if ($actorRole === false) {
            respond(401, ['success' => false, 'message' => 'Akun tidak ditemukan.']);
        }

        $action = $_GET['action'] ?? '';
        $id = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT);
        if (!$id) respond(400, ['success' => false, 'message' => 'ID pemilik foto tidak valid.']);
        if ($action === 'update_avatar') {
            $target = $pdo->prepare('SELECT avatar_image FROM users WHERE id = ?');
            $target->execute([$id]);
            $oldPath = $target->fetchColumn();
            if ($oldPath === false) respond(404, ['success' => false, 'message' => 'Akun tidak ditemukan.']);
            if ($actorRole !== 'admin' && $id !== $userId) {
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
            if ($actorRole !== 'admin' && (int)$collector['user_id'] !== $userId) {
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

    if ($resource === 'auth' && $method === 'POST' && ($_GET['action'] ?? '') === 'register_collector') {
        $body = json_decode($_POST['payload'] ?? '', true);
        if (!is_array($body)) {
            respond(400, ['success' => false, 'message' => 'Data pendaftaran tidak valid.']);
        }
        $required = ['name', 'email', 'phone', 'password', 'shop_name', 'shop_address', 'district'];
        foreach ($required as $field) {
            if (trim((string)($body[$field] ?? '')) === '') {
                respond(422, ['success' => false, 'message' => 'Lengkapi semua data pendaftaran.']);
            }
        }
        if (strlen((string)$body['password']) < 8) {
            respond(422, ['success' => false, 'message' => 'Kata sandi minimal 8 karakter.']);
        }
        if (!filter_var($body['email'], FILTER_VALIDATE_EMAIL)) {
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
        $userInsert = $pdo->prepare(
            "INSERT INTO users (name, email, phone, role, status, password_hash) "
            . "VALUES (?, ?, ?, 'pengepul', 'pending', ?)"
        );
        $userInsert->execute([
            trim((string)$body['name']),
            strtolower(trim((string)$body['email'])),
            trim((string)$body['phone']),
            password_hash((string)$body['password'], PASSWORD_DEFAULT),
        ]);
        $newUserId = (int)$pdo->lastInsertId();
        $collectorInsert = $pdo->prepare(
            'INSERT INTO collectors (user_id, name, owner, phone, address, district, '
            . 'open_time, close_time, accepted_categories, is_open, is_verified, '
            . 'review_note, ktp_image, shop_image) '
            . 'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 0, \'\', ?, ?)'
        );
        $collectorInsert->execute([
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
        $user = $userQuery->fetch();
        $user['session_token'] = issue_session_token($user);
        $pdo->commit();
        $uploadedImagePaths = [];
        respond(201, ['success' => true, 'data' => public_user($user)]);
    }

    if ($resource === 'auth' && $method === 'POST' && ($_GET['action'] ?? '') === 'login') {
        $body = read_body();
        $statement = $pdo->prepare(
            "SELECT users.* FROM users
            WHERE users.email = :email AND (
                users.status = 'active'
                OR (
                    users.role = 'pengepul'
                    AND EXISTS (
                        SELECT 1 FROM collectors
                        WHERE collectors.user_id = users.id
                            AND collectors.is_verified = 0
                            AND (
                                users.status = 'pending'
                                OR (
                                    users.status = 'inactive'
                                    AND collectors.review_note <> ''
                                )
                            )
                    )
                )
            )
            LIMIT 1"
        );
        $statement->execute([
            'email' => trim((string)($body['email'] ?? '')),
        ]);
        $user = $statement->fetch();
        if (!$user || !password_verify((string)($body['password'] ?? ''), $user['password_hash'])) {
            respond(401, ['success' => false, 'message' => 'Email atau kata sandi salah.']);
        }
        $user['session_token'] = issue_session_token($user);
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
        $isMultipart = str_contains(
            strtolower($_SERVER['CONTENT_TYPE'] ?? ''),
            'multipart/form-data',
        );
        if ($resource === 'topups' && $isMultipart) {
            $body = $_POST;
            $collectorId = filter_var($body['collector_id'] ?? null, FILTER_VALIDATE_INT);
            $amount = filter_var($body['amount'] ?? null, FILTER_VALIDATE_INT);
            if (
                trim((string)($body['code'] ?? '')) === ''
                || $collectorId === false || $collectorId < 1
                || $amount === false || $amount < 1
                || trim((string)($body['sender'] ?? '')) === ''
            ) {
                respond(422, ['success' => false, 'message' => 'Data top-up tidak valid.']);
            }
            $actorId = authenticated_user_id();
            if ($actorId === null) {
                respond(401, ['success' => false, 'message' => 'Silakan masuk kembali.']);
            }
            $ownerQuery = $pdo->prepare('SELECT user_id FROM collectors WHERE id = ?');
            $ownerQuery->execute([$collectorId]);
            if ((int)$ownerQuery->fetchColumn() !== $actorId) {
                respond(403, ['success' => false, 'message' => 'Tidak berhak mengajukan top-up ini.']);
            }
            $proofPath = store_private_image(
                $_FILES['proof_image'] ?? [],
                'topups',
                5 * 1024 * 1024,
            );
            $uploadedImagePaths[] = $proofPath;
            $body['proof_image'] = $proofPath;
        } elseif ($resource === 'pickup_requests' && $isMultipart) {
            $body = json_decode($_POST['payload'] ?? '', true);
            if (!is_array($body)) {
                respond(400, ['success' => false, 'message' => 'Data permintaan tidak valid.']);
            }
            $actorId = authenticated_user_id();
            if ($actorId === null) {
                respond(401, ['success' => false, 'message' => 'Silakan masuk kembali.']);
            }
            if ((int)($body['user_id'] ?? 0) !== $actorId) {
                respond(403, ['success' => false, 'message' => 'Tidak berhak mengirim foto permintaan ini.']);
            }
            $photoPath = store_private_image(
                $_FILES['photo_image'] ?? [],
                'pickup_requests',
                5 * 1024 * 1024,
            );
            $uploadedImagePaths[] = $photoPath;
            $body['photo_image'] = $photoPath;
        } else {
            $body = read_body();
        }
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
        if ($uploadedImagePaths) $pdo->beginTransaction();
        $statement = $pdo->prepare("INSERT INTO `{$table}` ({$names}) VALUES ({$marks})");
        $statement->execute($values);
        $newId = (int)$pdo->lastInsertId();
        $select = $pdo->prepare("SELECT * FROM `{$table}` WHERE id = ?");
        $select->execute([$newId]);
        $row = $select->fetch();
        if ($pdo->inTransaction()) $pdo->commit();
        $uploadedImagePaths = [];
        $row = decode_json_fields($row, $definition['json']);
        if ($resource === 'users') {
            $row['session_token'] = issue_session_token($row);
            $row = public_user($row);
        }
        respond(201, ['success' => true, 'data' => $row]);
    }

    if ($method === 'PUT') {
        if (!$id) respond(400, ['success' => false, 'message' => 'ID wajib diisi.']);
        $body = read_body();
        $acceptPickupRequest = $resource === 'pickup_requests'
            && ($body['status'] ?? null) === 'dijadwalkan';
        if ($acceptPickupRequest) {
            $actorId = authenticated_user_id();
            if ($actorId === null) {
                respond(401, ['success' => false, 'message' => 'Silakan masuk kembali.']);
            }

            $pdo->beginTransaction();
            $requestQuery = $pdo->prepare(
                'SELECT collector_id, status FROM pickup_requests WHERE id = ? FOR UPDATE'
            );
            $requestQuery->execute([$id]);
            $lockedRequest = $requestQuery->fetch();
            if (!$lockedRequest) {
                $pdo->rollBack();
                respond(404, ['success' => false, 'message' => 'Permintaan tidak ditemukan.']);
            }
            if ($lockedRequest['status'] !== 'menunggu') {
                $pdo->rollBack();
                respond(409, [
                    'success' => false,
                    'message' => 'Permintaan sudah diambil atau tidak lagi tersedia.',
                ]);
            }

            $collectorId = (int)$lockedRequest['collector_id'];
            $collectorQuery = $pdo->prepare(
                'SELECT id FROM collectors WHERE id = ? AND user_id = ? FOR UPDATE'
            );
            $collectorQuery->execute([$collectorId, $actorId]);
            if (!$collectorQuery->fetch()) {
                $pdo->rollBack();
                respond(403, [
                    'success' => false,
                    'message' => 'Tidak berhak menerima permintaan ini.',
                ]);
            }

            $balanceQuery = $pdo->prepare(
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
            $balanceQuery->execute([$collectorId, $collectorId]);
            if ((int)$balanceQuery->fetchColumn() < MINIMUM_COLLECTOR_DEPOSIT) {
                $pdo->rollBack();
                respond(409, [
                    'success' => false,
                    'message' => 'Saldo deposit minimal Rp 50.000 untuk menerima permintaan. Isi saldo terlebih dahulu.',
                ]);
            }

            $body = ['status' => 'dijadwalkan'];
        }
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
        if ($acceptPickupRequest) $pdo->commit();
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
    cleanup_uploaded_images($uploadedImagePaths);
    error_log($error->getMessage());
    respond(500, ['success' => false, 'message' => 'Kesalahan database. Periksa skema dan konfigurasi koneksi.']);
} catch (Throwable $error) {
    if (isset($pdo) && $pdo->inTransaction()) $pdo->rollBack();
    cleanup_uploaded_images($uploadedImagePaths);
    error_log($error->getMessage());
    respond(500, ['success' => false, 'message' => 'Kesalahan server.']);
}
