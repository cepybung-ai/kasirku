<?php
// Perangkat:
//   GET    /devices.php            -> daftar perangkat aktif + batas
//   DELETE /devices.php?id=123     -> cabut perangkat (khusus owner)
// Mengelola perangkat tetap boleh walau cloud sudah kedaluwarsa.
require __DIR__ . '/_bootstrap.php';

$auth = require_auth();
$pdo = db();
$storeId = $auth['store_id'];
$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'GET') {
    $stmt = $pdo->prepare('SELECT device_limit FROM stores WHERE id = ?');
    $stmt->execute([$storeId]);
    $limit = (int) $stmt->fetchColumn();
    $devices = active_devices($pdo, $storeId, $auth['device_id']);
    respond(200, [
        'devices' => $devices,
        'device_limit' => $limit,
        'devices_used' => count($devices),
        'server_time' => gmdate('c'),
    ]);
}

if ($method === 'DELETE') {
    require_owner($auth);
    $id = (int) ($_GET['id'] ?? 0);
    if ($id <= 0) {
        fail(400, 'Perangkat tidak ditemukan.');
    }
    $stmt = $pdo->prepare('SELECT id, device_id FROM devices WHERE id = ? AND store_id = ?');
    $stmt->execute([$id, $storeId]);
    $device = $stmt->fetch();
    if ($device === false) {
        fail(404, 'Perangkat tidak ditemukan.', 'device_not_found');
    }

    $pdo->beginTransaction();
    try {
        $pdo->prepare('UPDATE devices SET revoked_at = ? WHERE id = ? AND store_id = ?')
            ->execute([now_utc(), $id, $storeId]);
        // Token perangkat yang dicabut langsung tidak berlaku lagi.
        $pdo->prepare('DELETE FROM tokens WHERE store_id = ? AND device_id = ?')
            ->execute([$storeId, $device['device_id']]);
        $pdo->commit();
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }

    respond(200, ['ok' => true]);
}

fail(405, 'Metode tidak didukung.');
