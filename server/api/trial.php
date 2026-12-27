<?php
// POST /trial.php
// Body: {store_name, phone, email?, password, device_id, device_name, platform?}
// Daftar toko baru + owner + trial cloud (default 14 hari) + perangkat pertama.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}

$body = json_body();
$storeName = trim((string) ($body['store_name'] ?? ''));
$phoneRaw = trim((string) ($body['phone'] ?? ''));
$emailRaw = trim((string) ($body['email'] ?? ''));
$password = (string) ($body['password'] ?? '');
[$deviceId, $deviceName, $platform] = device_fields($body);

if ($storeName === '' || strlen($storeName) > 190) {
    fail(400, 'Nama toko wajib diisi (maksimal 190 karakter).');
}
$phone = normalize_phone($phoneRaw);
if ($phone === null) {
    fail(400, 'Nomor HP tidak valid. Contoh: 081234567890.');
}
$email = null;
if ($emailRaw !== '') {
    $email = normalize_email($emailRaw);
    if ($email === null) {
        fail(400, 'Email tidak valid.');
    }
}
if (strlen($password) < 6) {
    fail(400, 'Password minimal 6 karakter.');
}

$config = load_config();
$trialDays = max(1, (int) ($config['trial_days'] ?? 14));
$deviceLimit = max(1, (int) ($config['device_limit'] ?? 2));

$pdo = db();
$now = now_utc();
$trialEnd = gmdate('Y-m-d H:i:s', time() + $trialDays * 86400);

$fingerprints = [
    'phone:' . hash('sha256', $phone),
    'device:' . hash('sha256', $deviceId),
];
if ($email !== null) {
    $fingerprints[] = 'email:' . hash('sha256', $email);
}

$pdo->beginTransaction();
try {
    // Cegah trial berulang untuk nomor, email, atau perangkat yang sama.
    $placeholders = implode(',', array_fill(0, count($fingerprints), '?'));
    $stmt = $pdo->prepare("SELECT fingerprint FROM trial_fingerprints WHERE fingerprint IN ($placeholders)");
    $stmt->execute($fingerprints);
    if ($stmt->fetchColumn() !== false) {
        throw new DomainException('Trial hanya bisa dicoba sekali untuk nomor, email, atau perangkat ini.');
    }

    // Nomor/email sudah dipakai akun lain -> arahkan untuk masuk.
    $stmt = $pdo->prepare('SELECT id FROM users WHERE phone = ?' . ($email !== null ? ' OR email = ?' : ''));
    $stmt->execute($email !== null ? [$phone, $email] : [$phone]);
    if ($stmt->fetchColumn() !== false) {
        $pdo->rollBack();
        fail(409, 'Nomor HP atau email sudah terdaftar. Silakan masuk.', 'already_registered');
    }

    // Kode toko unik 6 karakter.
    $storeCode = null;
    for ($i = 0; $i < 20; $i++) {
        $candidate = random_store_code();
        $stmt = $pdo->prepare('SELECT 1 FROM stores WHERE code = ?');
        $stmt->execute([$candidate]);
        if ($stmt->fetchColumn() === false) {
            $storeCode = $candidate;
            break;
        }
    }
    if ($storeCode === null) {
        throw new RuntimeException('Gagal membuat kode toko unik.');
    }

    $pdo->prepare(
        'INSERT INTO stores (name, code, device_limit, trial_started_at, trial_ends_at, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)'
    )->execute([$storeName, $storeCode, $deviceLimit, $now, $trialEnd, $now, $now]);
    $storeId = (int) $pdo->lastInsertId();

    $pdo->prepare(
        'INSERT INTO users (store_id, role, name, email, phone, password_hash, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    )->execute([
        $storeId,
        'owner',
        'Pemilik',
        $email,
        $phone,
        password_hash($password, PASSWORD_DEFAULT),
        $now,
        $now,
    ]);
    $userId = (int) $pdo->lastInsertId();

    $insertFp = $pdo->prepare('INSERT INTO trial_fingerprints (fingerprint, created_at) VALUES (?, ?)');
    foreach ($fingerprints as $fp) {
        $insertFp->execute([$fp, $now]);
    }

    register_device($pdo, $storeId, $userId, $deviceId, $deviceName, $platform);
    $tok = create_token($pdo, $userId, $storeId, $deviceId);

    $pdo->commit();
} catch (DomainException $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    fail(409, $e->getMessage(), 'trial_used');
} catch (PDOException $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    $sqlState = (string) $e->getCode();
    $driverCode = $e->errorInfo[1] ?? null;
    if ($sqlState === '23000' || $driverCode === 1062 || $driverCode === 19) {
        fail(409, 'Nomor HP, email, atau perangkat ini sudah pernah dipakai. Silakan masuk atau hubungi admin.', 'already_registered');
    }
    throw $e;
} catch (Throwable $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    throw $e;
}

$user = [
    'id' => $userId,
    'store_id' => $storeId,
    'role' => 'owner',
    'name' => 'Pemilik',
    'email' => $email,
    'phone' => $phone,
    'username' => null,
];
respond(201, session_response($pdo, $user, $tok['token'], $tok['expires_at'], $deviceId));
