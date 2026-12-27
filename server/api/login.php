<?php
// POST /login.php
// Owner:   {email|phone, password, device_id, device_name, platform?}
// Kasir:   {store_code, username, pin, device_id, device_name, platform?}
// Hasil: token + data toko + status paket + daftar perangkat.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}

$body = json_body();
[$deviceId, $deviceName, $platform] = device_fields($body);

$pdo = db();
$isCashierLogin = trim((string) ($body['store_code'] ?? '')) !== '';

if ($isCashierLogin) {
    $storeCode = strtoupper(trim((string) $body['store_code']));
    $username = strtolower(trim((string) ($body['username'] ?? '')));
    $pin = (string) ($body['pin'] ?? '');
    if ($username === '' || $pin === '') {
        fail(400, 'Kode toko, nama kasir, dan PIN wajib diisi.');
    }
    $stmt = $pdo->prepare(
        "SELECT u.* FROM users u JOIN stores s ON s.id = u.store_id
         WHERE s.code = ? AND u.role = 'cashier' AND u.username = ?"
    );
    $stmt->execute([$storeCode, $username]);
    $user = $stmt->fetch();
    if ($user === false || empty($user['pin_hash']) || !password_verify($pin, $user['pin_hash'])) {
        usleep(300000);
        fail(401, 'Kode toko, nama kasir, atau PIN salah.', 'invalid_credentials');
    }
} else {
    $password = (string) ($body['password'] ?? '');
    $emailRaw = trim((string) ($body['email'] ?? ''));
    $phoneRaw = trim((string) ($body['phone'] ?? ''));
    if (($emailRaw === '' && $phoneRaw === '') || $password === '') {
        fail(400, 'Email/nomor HP dan password wajib diisi.');
    }

    if ($emailRaw !== '') {
        $email = normalize_email($emailRaw);
        if ($email === null) {
            fail(400, 'Email tidak valid.');
        }
        $stmt = $pdo->prepare("SELECT * FROM users WHERE role = 'owner' AND email = ?");
        $stmt->execute([$email]);
    } else {
        $phone = normalize_phone($phoneRaw);
        if ($phone === null) {
            fail(400, 'Nomor HP tidak valid.');
        }
        $stmt = $pdo->prepare("SELECT * FROM users WHERE role = 'owner' AND phone = ?");
        $stmt->execute([$phone]);
    }
    $user = $stmt->fetch();
    if ($user === false || empty($user['password_hash']) || !password_verify($password, $user['password_hash'])) {
        usleep(300000);
        fail(401, 'Email/nomor HP atau password salah.', 'invalid_credentials');
    }
}

$pdo->beginTransaction();
try {
    register_device(
        $pdo,
        (int) $user['store_id'],
        (int) $user['id'],
        $deviceId,
        $deviceName,
        $platform
    );
    $tok = create_token($pdo, (int) $user['id'], (int) $user['store_id'], $deviceId);
    $pdo->commit();
} catch (Throwable $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    throw $e;
}

respond(200, session_response($pdo, $user, $tok['token'], $tok['expires_at'], $deviceId));
