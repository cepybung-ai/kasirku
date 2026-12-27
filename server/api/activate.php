<?php
// POST /activate.php  {code}
// Masukkan kode lisensi untuk mengaktifkan / memperpanjang cloud.
// Hanya pemilik toko yang boleh.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}

$auth = require_auth();
require_owner($auth);

$body = json_body();
$code = strtoupper(trim((string) ($body['code'] ?? '')));
if ($code === '' || strlen($code) > 64) {
    fail(400, 'Kode aktivasi wajib diisi.');
}
$codeHash = hash('sha256', $code);

$pdo = db();
$sqlite = is_sqlite($pdo);
$pdo->beginTransaction();
try {
    $lock = $sqlite ? '' : ' FOR UPDATE';

    $stmt = $pdo->prepare('SELECT * FROM license_codes WHERE code_hash = ?' . $lock);
    $stmt->execute([$codeHash]);
    $license = $stmt->fetch();
    if ($license === false || $license['used_at'] !== null) {
        $pdo->rollBack();
        fail(404, 'Kode aktivasi tidak valid atau sudah dipakai.', 'code_invalid');
    }

    $stmt = $pdo->prepare('SELECT * FROM stores WHERE id = ?' . $lock);
    $stmt->execute([$auth['store_id']]);
    $store = $stmt->fetch();
    if ($store === false) {
        $pdo->rollBack();
        fail(404, 'Toko tidak ditemukan.', 'store_not_found');
    }

    $now = time();
    $base = $now;
    if (!empty($store['paid_until'])) {
        $ts = strtotime($store['paid_until'] . ' UTC');
        if ($ts !== false && $ts > $base) {
            $base = $ts;
        }
    }
    // Sisa masa trial tetap dihitung: langganan mulai setelah trial selesai.
    if (!empty($store['trial_ends_at'])) {
        $ts = strtotime($store['trial_ends_at'] . ' UTC');
        if ($ts !== false && $ts > $base) {
            $base = $ts;
        }
    }

    $durationDays = max(1, (int) $license['duration_days']);
    $newPaidUntil = gmdate('Y-m-d H:i:s', $base + $durationDays * 86400);
    $nowUtc = now_utc();

    $newDeviceLimit = (int) $store['device_limit'];
    if ($license['device_limit'] !== null) {
        $newDeviceLimit = max($newDeviceLimit, (int) $license['device_limit']);
    }

    $pdo->prepare('UPDATE stores SET paid_until = ?, device_limit = ?, updated_at = ? WHERE id = ?')
        ->execute([$newPaidUntil, $newDeviceLimit, $nowUtc, $auth['store_id']]);
    $pdo->prepare('UPDATE license_codes SET used_by_store_id = ?, used_at = ? WHERE id = ?')
        ->execute([$auth['store_id'], $nowUtc, $license['id']]);

    $pdo->commit();
} catch (Throwable $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    throw $e;
}

$ctx = store_context($pdo, $auth['store_id'], $auth['device_id']);
respond(200, array_merge([
    'activated' => [
        'plan_code' => $license['plan_code'],
        'duration_days' => $durationDays,
        'paid_until' => iso_utc($newPaidUntil),
    ],
], $ctx));
