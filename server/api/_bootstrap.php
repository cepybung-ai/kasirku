<?php
// Kode bersama untuk semua file API KasirKu Cloud:
// database, jawaban JSON, autentikasi multi-tenant, dan status langganan.
declare(strict_types=1);

ini_set('display_errors', '0');
date_default_timezone_set('UTC');

set_exception_handler(function (Throwable $e): void {
    error_log('KasirKu: ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
    if (!headers_sent()) {
        http_response_code(500);
        header('Content-Type: application/json; charset=utf-8');
    }
    echo json_encode(['error' => 'Terjadi kesalahan pada server.'], JSON_UNESCAPED_UNICODE);
});

/** Kirim jawaban error lalu berhenti. */
function fail(int $status, string $message, ?string $code = null): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    $payload = ['error' => $message];
    if ($code !== null) {
        $payload['code'] = $code;
    }
    echo json_encode($payload, JSON_UNESCAPED_UNICODE);
    exit;
}

/** Kirim jawaban sukses JSON lalu berhenti. */
function respond(int $status, $data): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}

/** Baca config.php. Untuk pengujian lokal, env KASIRKU_DB_DSN bisa menimpa DSN. */
function load_config(): array
{
    static $config = null;
    if ($config !== null) {
        return $config;
    }
    $file = __DIR__ . '/config.php';
    if (!is_file($file)) {
        fail(500, 'Server belum diatur: file config.php belum ada.');
    }
    $config = require $file;
    if (!is_array($config) || empty($config['db']['dsn'])) {
        fail(500, 'File config.php belum lengkap.');
    }
    $dsn = getenv('KASIRKU_DB_DSN');
    if ($dsn !== false && $dsn !== '') {
        $config['db']['dsn'] = $dsn;
        $config['db']['user'] = (string) (getenv('KASIRKU_DB_USER') ?: '');
        $config['db']['pass'] = (string) (getenv('KASIRKU_DB_PASS') ?: '');
    }
    return $config;
}

function db(): PDO
{
    static $pdo = null;
    if ($pdo instanceof PDO) {
        return $pdo;
    }
    $config = load_config();
    try {
        $pdo = new PDO($config['db']['dsn'], $config['db']['user'] ?? '', $config['db']['pass'] ?? '', [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
        if ($pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'mysql') {
            $pdo->exec("SET time_zone = '+00:00'");
        } elseif ($pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'sqlite') {
            $pdo->exec('PRAGMA foreign_keys = ON');
        }
    } catch (PDOException $e) {
        error_log('KasirKu DB: ' . $e->getMessage());
        fail(500, 'Server tidak dapat terhubung ke database. Periksa config.php.');
    }
    return $pdo;
}

function is_sqlite(PDO $pdo): bool
{
    return $pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'sqlite';
}

function now_utc(): string
{
    return gmdate('Y-m-d H:i:s');
}

/** Isi permintaan berupa JSON. */
function json_body(): array
{
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') {
        return [];
    }
    $data = json_decode($raw, true);
    if (!is_array($data)) {
        fail(400, 'Format data tidak valid.');
    }
    return $data;
}

/** Ambil token "Authorization: Bearer ..." dari header. */
function bearer_token(): ?string
{
    $header = '';
    if (!empty($_SERVER['HTTP_AUTHORIZATION'])) {
        $header = $_SERVER['HTTP_AUTHORIZATION'];
    } elseif (!empty($_SERVER['REDIRECT_HTTP_AUTHORIZATION'])) {
        $header = $_SERVER['REDIRECT_HTTP_AUTHORIZATION'];
    } elseif (function_exists('getallheaders')) {
        foreach (getallheaders() as $name => $value) {
            if (strtolower((string) $name) === 'authorization') {
                $header = (string) $value;
            }
        }
    }
    if (preg_match('/Bearer\s+(\S+)/i', $header, $match)) {
        return $match[1];
    }
    return null;
}

// ---------------------------------------------------------------
// Utilitas data
// ---------------------------------------------------------------

/** UUID v4 untuk sinkronisasi (produk & penjualan). */
function uuid_v4(): string
{
    $data = random_bytes(16);
    $data[6] = chr((ord($data[6]) & 0x0f) | 0x40);
    $data[8] = chr((ord($data[8]) & 0x3f) | 0x80);
    return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($data), 4));
}

/** 6 karakter kode toko untuk login kasir (tanpa 0/O/1/I). */
function random_store_code(): string
{
    $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    $code = '';
    for ($i = 0; $i < 6; $i++) {
        $code .= $alphabet[random_int(0, strlen($alphabet) - 1)];
    }
    return $code;
}

/** 10.0 -> "10", 0.5 -> "0.5" */
function format_qty(float $n): string
{
    $text = rtrim(rtrim(number_format($n, 3, '.', ''), '0'), '.');
    return $text === '' ? '0' : $text;
}

/** Waktu database (UTC "Y-m-d H:i:s") -> ISO 8601. */
function iso_utc(?string $datetime): ?string
{
    if ($datetime === null || $datetime === '') {
        return null;
    }
    $ts = strtotime($datetime . ' UTC');
    return $ts === false ? null : gmdate('c', $ts);
}

/** Normalkan nomor HP Indonesia: +62 812-3456 -> 08123456. Null bila tidak valid. */
function normalize_phone(string $input): ?string
{
    $digits = preg_replace('/\D+/', '', trim($input));
    if ($digits === null || $digits === '') {
        return null;
    }
    if (str_starts_with($digits, '62')) {
        $digits = '0' . substr($digits, 2);
    } elseif (str_starts_with($digits, '8')) {
        $digits = '0' . $digits;
    }
    if (!preg_match('/^0\d{8,14}$/', $digits)) {
        return null;
    }
    return $digits;
}

/** Null bila format email tidak valid. */
function normalize_email(string $input): ?string
{
    $email = strtolower(trim($input));
    return filter_var($email, FILTER_VALIDATE_EMAIL) ? $email : null;
}

/** Data perangkat dari body JSON: [device_id, device_name, platform]. */
function device_fields(array $body): array
{
    $deviceId = trim((string) ($body['device_id'] ?? ''));
    $deviceName = trim((string) ($body['device_name'] ?? ''));
    $platform = strtolower(trim((string) ($body['platform'] ?? '')));

    if ($deviceId === '' || strlen($deviceId) < 8 || strlen($deviceId) > 100) {
        fail(400, 'Identitas perangkat (device_id) tidak valid.', 'device_required');
    }
    if ($deviceName === '') {
        $deviceName = 'Perangkat';
    }
    if (strlen($deviceName) > 120) {
        fail(400, 'Nama perangkat terlalu panjang.');
    }
    if (strlen($platform) > 30) {
        $platform = substr($platform, 0, 30);
    }
    return [$deviceId, $deviceName, $platform];
}

// ---------------------------------------------------------------
// Status langganan & paket
// ---------------------------------------------------------------

/**
 * Hitung status cloud sebuah toko.
 *
 * state: pro | trial | grace | expired
 * active=true berarti endpoint cloud boleh dipakai.
 */
function plan_status(array $store): array
{
    $config = load_config();
    $now = time();
    $graceDays = max(0, (int) ($config['grace_days'] ?? 7));
    $trialEnd = !empty($store['trial_ends_at']) ? strtotime($store['trial_ends_at'] . ' UTC') : null;
    $paidUntil = !empty($store['paid_until']) ? strtotime($store['paid_until'] . ' UTC') : null;

    $state = 'expired';
    $graceUntil = null;
    if ($paidUntil !== null && $paidUntil > $now) {
        $state = 'pro';
    } elseif ($trialEnd !== null && $trialEnd > $now) {
        $state = 'trial';
    } elseif ($paidUntil !== null) {
        $graceEnd = $paidUntil + $graceDays * 86400;
        if ($graceEnd > $now) {
            $state = 'grace';
            $graceUntil = gmdate('Y-m-d H:i:s', $graceEnd);
        }
    }

    return [
        'state' => $state,
        'active' => in_array($state, ['trial', 'pro', 'grace'], true),
        'trial_started_at' => iso_utc($store['trial_started_at'] ?? null),
        'trial_ends_at' => iso_utc($store['trial_ends_at'] ?? null),
        'paid_until' => iso_utc($store['paid_until'] ?? null),
        'grace_until' => iso_utc($graceUntil),
        'device_limit' => (int) ($store['device_limit'] ?? 2),
    ];
}

/** Daftar perangkat aktif milik toko. */
function active_devices(PDO $pdo, int $storeId, ?string $currentDeviceId = null): array
{
    $stmt = $pdo->prepare(
        'SELECT id, device_id, name, platform, last_seen_at, created_at
         FROM devices WHERE store_id = ? AND revoked_at IS NULL
         ORDER BY created_at, id'
    );
    $stmt->execute([$storeId]);
    $out = [];
    foreach ($stmt->fetchAll() as $row) {
        $out[] = [
            'id' => (int) $row['id'],
            'device_id' => $row['device_id'],
            'name' => $row['name'],
            'platform' => $row['platform'],
            'last_seen_at' => iso_utc($row['last_seen_at']),
            'created_at' => iso_utc($row['created_at']),
            'current' => $currentDeviceId !== null && hash_equals((string) $row['device_id'], $currentDeviceId),
        ];
    }
    return $out;
}

/** Data toko + paket + perangkat untuk jawaban API. */
function store_context(PDO $pdo, int $storeId, ?string $currentDeviceId = null): array
{
    $stmt = $pdo->prepare('SELECT * FROM stores WHERE id = ?');
    $stmt->execute([$storeId]);
    $store = $stmt->fetch();
    if ($store === false) {
        fail(404, 'Toko tidak ditemukan.', 'store_not_found');
    }
    $plan = plan_status($store);
    $devices = active_devices($pdo, $storeId, $currentDeviceId);
    return [
        'store' => [
            'id' => (int) $store['id'],
            'name' => $store['name'],
            'code' => $store['code'],
        ],
        'plan' => [
            'state' => $plan['state'],
            'active' => $plan['active'],
            'cloud' => $plan['active'],
            'trial_started_at' => $plan['trial_started_at'],
            'trial_ends_at' => $plan['trial_ends_at'],
            'paid_until' => $plan['paid_until'],
            'grace_until' => $plan['grace_until'],
            'device_limit' => (int) $store['device_limit'],
            'devices_used' => count($devices),
        ],
        'devices' => $devices,
        'server_time' => gmdate('c'),
    ];
}

// ---------------------------------------------------------------
// Autentikasi & perangkat
// ---------------------------------------------------------------

function require_auth(): array
{
    $token = bearer_token();
    if ($token === null) {
        fail(401, 'Anda belum masuk.', 'unauthenticated');
    }
    $pdo = db();
    $tokenHash = hash('sha256', $token);
    $stmt = $pdo->prepare(
        'SELECT u.id AS user_id, u.store_id, u.role, u.name, u.email, u.phone, u.username,
                t.device_id, t.expires_at AS token_expires_at,
                s.name AS s_name, s.code AS s_code, s.device_limit,
                s.trial_started_at, s.trial_ends_at, s.paid_until,
                s.created_at AS s_created_at, s.updated_at AS s_updated_at
         FROM tokens t
         JOIN users u ON u.id = t.user_id AND u.store_id = t.store_id
         JOIN stores s ON s.id = t.store_id
         WHERE t.token_hash = ?'
    );
    $stmt->execute([$tokenHash]);
    $row = $stmt->fetch();
    if ($row === false || strtotime($row['token_expires_at'] . ' UTC') < time()) {
        fail(401, 'Sesi berakhir. Silakan masuk lagi.', 'session_expired');
    }

    $pdo->prepare('UPDATE tokens SET last_used_at = ? WHERE token_hash = ?')
        ->execute([now_utc(), $tokenHash]);

    return [
        'user_id' => (int) $row['user_id'],
        'store_id' => (int) $row['store_id'],
        'role' => $row['role'],
        'name' => $row['name'],
        'email' => $row['email'],
        'phone' => $row['phone'],
        'username' => $row['username'],
        'device_id' => $row['device_id'],
        'store' => [
            'id' => (int) $row['store_id'],
            'name' => $row['s_name'],
            'code' => $row['s_code'],
            'device_limit' => (int) $row['s_device_limit'],
            'trial_started_at' => $row['trial_started_at'],
            'trial_ends_at' => $row['trial_ends_at'],
            'paid_until' => $row['paid_until'],
            'created_at' => $row['s_created_at'],
            'updated_at' => $row['s_updated_at'],
        ],
    ];
}

/** Wajib login DAN masa cloud masih aktif (trial/pro/grace). */
function require_cloud(): array
{
    $auth = require_auth();
    $plan = plan_status($auth['store']);
    if (!$plan['active']) {
        fail(
            403,
            'Masa aktif cloud sudah berakhir. Aplikasi tetap bisa dipakai offline; perpanjang untuk mengaktifkan cloud lagi.',
            'cloud_expired'
        );
    }
    $auth['plan'] = $plan;
    return $auth;
}

function require_owner(array $auth): void
{
    if ($auth['role'] !== 'owner') {
        fail(403, 'Hanya pemilik toko yang boleh melakukan ini.', 'forbidden');
    }
}

/**
 * Daftarkan / aktifkan perangkat saat login, dengan batas device_limit toko.
 * Melempar fail(403, ..., 'device_limit') bila batas sudah penuh.
 */
function register_device(PDO $pdo, int $storeId, int $userId, string $deviceId, string $deviceName, string $platform): void
{
    $sqlite = is_sqlite($pdo);
    $ownTx = !$pdo->inTransaction();
    if ($ownTx) {
        $pdo->beginTransaction();
    }
    try {
        $lockSql = 'SELECT id, device_limit FROM stores WHERE id = ?' . ($sqlite ? '' : ' FOR UPDATE');
        $stmt = $pdo->prepare($lockSql);
        $stmt->execute([$storeId]);
        $store = $stmt->fetch();
        if ($store === false) {
            if ($ownTx) {
                $pdo->rollBack();
            }
            fail(404, 'Toko tidak ditemukan.', 'store_not_found');
        }
        $limit = (int) $store['device_limit'];
        $now = now_utc();

        $stmt = $pdo->prepare('SELECT id, revoked_at FROM devices WHERE store_id = ? AND device_id = ?');
        $stmt->execute([$storeId, $deviceId]);
        $existing = $stmt->fetch();

        if ($existing !== false && $existing['revoked_at'] === null) {
            $pdo->prepare('UPDATE devices SET user_id = ?, name = ?, platform = ?, last_seen_at = ? WHERE id = ?')
                ->execute([$userId, $deviceName, $platform, $now, $existing['id']]);
            if ($ownTx) {
                $pdo->commit();
            }
            return;
        }

        $stmt = $pdo->prepare('SELECT COUNT(*) FROM devices WHERE store_id = ? AND revoked_at IS NULL');
        $stmt->execute([$storeId]);
        $used = (int) $stmt->fetchColumn();
        if ($used >= $limit) {
            if ($ownTx) {
                $pdo->rollBack();
            }
            fail(
                403,
                sprintf(
                    'Batas %d perangkat sudah tercapai. Cabut salah satu perangkat di menu Perangkat untuk menggantinya.',
                    $limit
                ),
                'device_limit'
            );
        }

        if ($existing !== false) {
            $pdo->prepare(
                'UPDATE devices SET user_id = ?, name = ?, platform = ?, last_seen_at = ?, revoked_at = NULL, created_at = ? WHERE id = ?'
            )->execute([$userId, $deviceName, $platform, $now, $now, $existing['id']]);
        } else {
            $pdo->prepare(
                'INSERT INTO devices (store_id, user_id, device_id, name, platform, last_seen_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)'
            )->execute([$storeId, $userId, $deviceId, $deviceName, $platform, $now, $now]);
        }

        if ($ownTx) {
            $pdo->commit();
        }
    } catch (Throwable $e) {
        if ($ownTx && $pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }
}

function create_token(PDO $pdo, int $userId, int $storeId, string $deviceId): array
{
    $config = load_config();
    $days = max(1, (int) ($config['token_days'] ?? 90));
    $token = bin2hex(random_bytes(32));
    $expiresTs = time() + $days * 86400;
    $expiresAt = gmdate('Y-m-d H:i:s', $expiresTs);
    $pdo->prepare(
        'INSERT INTO tokens (user_id, store_id, device_id, token_hash, expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?)'
    )->execute([$userId, $storeId, $deviceId, hash('sha256', $token), $expiresAt, now_utc()]);
    $pdo->prepare('DELETE FROM tokens WHERE expires_at < ?')->execute([now_utc()]);
    return ['token' => $token, 'expires_at' => iso_utc($expiresAt)];
}

/** Jawaban standar setelah login/trial berhasil. */
function session_response(PDO $pdo, array $user, string $token, string $expiresAt, string $deviceId): array
{
    return array_merge([
        'token' => $token,
        'expires_at' => $expiresAt,
        'role' => $user['role'],
        'user' => [
            'id' => (int) $user['id'],
            'name' => $user['name'],
            'email' => $user['email'],
            'phone' => $user['phone'],
            'username' => $user['username'],
        ],
    ], store_context($pdo, (int) $user['store_id'], $deviceId));
}

// ---------------------------------------------------------------
// Penjualan (dipakai checkout.php & sales.php)
// ---------------------------------------------------------------

function find_sale_id_by_uuid(PDO $pdo, int $storeId, string $saleUuid): ?int
{
    $stmt = $pdo->prepare('SELECT id FROM sales WHERE store_id = ? AND uuid = ?');
    $stmt->execute([$storeId, $saleUuid]);
    $id = $stmt->fetchColumn();
    return $id === false ? null : (int) $id;
}

/** Rincian barang untuk sekumpulan sale_id, dikelompokkan per sale_id. */
function sale_items_for(PDO $pdo, int $storeId, array $saleIds): array
{
    if (count($saleIds) === 0) {
        return [];
    }
    $placeholders = implode(',', array_fill(0, count($saleIds), '?'));
    $stmt = $pdo->prepare(
        "SELECT si.sale_id, si.product_id, p.uuid AS product_uuid, si.name, si.price, si.qty, si.subtotal
         FROM sale_items si
         LEFT JOIN products p ON p.id = si.product_id AND p.store_id = ?
         WHERE si.sale_id IN ($placeholders)
         ORDER BY si.id"
    );
    $stmt->execute(array_merge([$storeId], $saleIds));

    $bySale = [];
    foreach ($stmt->fetchAll() as $item) {
        $bySale[(int) $item['sale_id']][] = [
            'product_id' => $item['product_id'] === null ? null : (int) $item['product_id'],
            'product_uuid' => $item['product_uuid'],
            'name' => $item['name'],
            'price' => (float) $item['price'],
            'qty' => (float) $item['qty'],
            'subtotal' => (float) $item['subtotal'],
        ];
    }
    return $bySale;
}

/** Bentuk JSON satu penjualan lengkap dengan rincian barangnya. */
function sale_response(PDO $pdo, int $storeId, int $saleId): array
{
    $stmt = $pdo->prepare(
        'SELECT id, uuid, created_at, updated_at, total, paid, change_amount FROM sales WHERE id = ? AND store_id = ?'
    );
    $stmt->execute([$saleId, $storeId]);
    $sale = $stmt->fetch();
    if ($sale === false) {
        fail(404, 'Transaksi tidak ditemukan.', 'sale_not_found');
    }
    $items = sale_items_for($pdo, $storeId, [$saleId])[$saleId] ?? [];
    return [
        'id' => (int) $sale['id'],
        'uuid' => $sale['uuid'],
        'created_at' => iso_utc($sale['created_at']),
        'updated_at' => iso_utc($sale['updated_at']),
        'total' => (float) $sale['total'],
        'paid' => (float) $sale['paid'],
        'change' => (float) $sale['change_amount'],
        'change_amount' => (float) $sale['change_amount'],
        'items' => $items,
    ];
}
