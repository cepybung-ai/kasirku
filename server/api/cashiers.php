<?php
// Akun kasir dalam satu toko (khusus owner, cloud harus aktif):
//   GET    /cashiers.php                  -> daftar kasir
//   POST   /cashiers.php  {name, username, pin} -> tambah kasir
//   PUT    /cashiers.php  {id, name?, pin?}     -> ubah nama / PIN
//   DELETE /cashiers.php?id=123           -> hapus kasir
require __DIR__ . '/_bootstrap.php';

$auth = require_cloud();
require_owner($auth);
$pdo = db();
$storeId = $auth['store_id'];
$method = $_SERVER['REQUEST_METHOD'];

function cashier_out(array $row): array
{
    return [
        'id' => (int) $row['id'],
        'name' => $row['name'],
        'username' => $row['username'],
        'created_at' => iso_utc($row['created_at']),
    ];
}

function cashier_username(array $body): string
{
    $username = strtolower(trim((string) ($body['username'] ?? '')));
    if (!preg_match('/^[a-z0-9._-]{3,30}$/', $username)) {
        fail(400, 'Nama pengguna kasir 3-30 karakter: huruf kecil, angka, titik, garis bawah, atau strip.');
    }
    return $username;
}

function cashier_name(array $body): string
{
    $name = trim((string) ($body['name'] ?? ''));
    if ($name === '' || strlen($name) > 120) {
        fail(400, 'Nama kasir wajib diisi (maksimal 120 karakter).');
    }
    return $name;
}

function cashier_pin(array $body): string
{
    $pin = (string) ($body['pin'] ?? '');
    if (!preg_match('/^\d{4,6}$/', $pin)) {
        fail(400, 'PIN kasir harus 4-6 angka.');
    }
    return $pin;
}

if ($method === 'GET') {
    $stmt = $pdo->prepare(
        "SELECT id, name, username, created_at FROM users
         WHERE store_id = ? AND role = 'cashier' ORDER BY name, id"
    );
    $stmt->execute([$storeId]);
    respond(200, array_map('cashier_out', $stmt->fetchAll()));
}

if ($method === 'POST') {
    $body = json_body();
    $name = cashier_name($body);
    $username = cashier_username($body);
    $pin = cashier_pin($body);

    $stmt = $pdo->prepare("SELECT id FROM users WHERE store_id = ? AND username = ?");
    $stmt->execute([$storeId, $username]);
    if ($stmt->fetchColumn() !== false) {
        fail(409, 'Nama pengguna kasir sudah dipakai.', 'username_used');
    }

    $now = now_utc();
    try {
        $pdo->prepare(
            "INSERT INTO users (store_id, role, name, username, pin_hash, created_at, updated_at)
             VALUES (?, 'cashier', ?, ?, ?, ?, ?)"
        )->execute([$storeId, $name, $username, password_hash($pin, PASSWORD_DEFAULT), $now, $now]);
    } catch (PDOException $e) {
        $driverCode = $e->errorInfo[1] ?? null;
        if ((string) $e->getCode() === '23000' || $driverCode === 1062 || $driverCode === 19) {
            fail(409, 'Nama pengguna kasir sudah dipakai.', 'username_used');
        }
        throw $e;
    }
    $id = (int) $pdo->lastInsertId();
    $stmt = $pdo->prepare("SELECT id, name, username, created_at FROM users WHERE id = ? AND store_id = ?");
    $stmt->execute([$id, $storeId]);
    respond(201, cashier_out($stmt->fetch()));
}

if ($method === 'PUT') {
    $body = json_body();
    $id = (int) ($body['id'] ?? 0);
    if ($id <= 0) {
        fail(400, 'Kasir tidak ditemukan.');
    }
    $stmt = $pdo->prepare("SELECT id, name, username, created_at FROM users WHERE id = ? AND store_id = ? AND role = 'cashier'");
    $stmt->execute([$id, $storeId]);
    $cashier = $stmt->fetch();
    if ($cashier === false) {
        fail(404, 'Kasir tidak ditemukan.', 'cashier_not_found');
    }

    $name = array_key_exists('name', $body) ? cashier_name($body) : $cashier['name'];
    $pinHash = null;
    if (array_key_exists('pin', $body)) {
        $pinHash = password_hash(cashier_pin($body), PASSWORD_DEFAULT);
    }

    try {
        if ($pinHash !== null) {
            $pdo->prepare('UPDATE users SET name = ?, pin_hash = ?, updated_at = ? WHERE id = ? AND store_id = ?')
                ->execute([$name, $pinHash, now_utc(), $id, $storeId]);
        } else {
            $pdo->prepare('UPDATE users SET name = ?, updated_at = ? WHERE id = ? AND store_id = ?')
                ->execute([$name, now_utc(), $id, $storeId]);
        }
    } catch (Throwable $e) {
        throw $e;
    }

    $stmt = $pdo->prepare('SELECT id, name, username, created_at FROM users WHERE id = ? AND store_id = ?');
    $stmt->execute([$id, $storeId]);
    respond(200, cashier_out($stmt->fetch()));
}

if ($method === 'DELETE') {
    $id = (int) ($_GET['id'] ?? 0);
    if ($id <= 0) {
        fail(400, 'Kasir tidak ditemukan.');
    }
    $stmt = $pdo->prepare("SELECT id FROM users WHERE id = ? AND store_id = ? AND role = 'cashier'");
    $stmt->execute([$id, $storeId]);
    if ($stmt->fetchColumn() === false) {
        fail(404, 'Kasir tidak ditemukan.', 'cashier_not_found');
    }
    $pdo->prepare("DELETE FROM users WHERE id = ? AND store_id = ? AND role = 'cashier'")
        ->execute([$id, $storeId]);
    respond(200, ['ok' => true]);
}

fail(405, 'Metode tidak didukung.');
