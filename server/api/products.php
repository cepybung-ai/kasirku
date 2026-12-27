<?php
// Barang (khusus cloud aktif, terpisah per toko):
//   GET    /products.php                 -> daftar barang (yang belum dihapus)
//   GET    /products.php?since=<ISO>     -> barang yang berubah sejak waktu itu (termasuk yang dihapus)
//   POST   /products.php  {uuid?, name, barcode, price, stock} -> tambah / upsert (sinkron)
//   PUT    /products.php  {id|uuid, name, barcode, price, stock} -> ubah
//   DELETE /products.php?id=123|uuid=... -> hapus (soft delete, untuk sinkron)
require __DIR__ . '/_bootstrap.php';

$auth = require_cloud();
$pdo = db();
$storeId = $auth['store_id'];
$method = $_SERVER['REQUEST_METHOD'];

function product_out(array $row): array
{
    return [
        'id' => (int) $row['id'],
        'uuid' => $row['uuid'],
        'name' => $row['name'],
        'barcode' => $row['barcode'],
        'price' => (float) $row['price'],
        'stock' => (float) $row['stock'],
        'updated_at' => iso_utc($row['updated_at']),
        'deleted' => $row['deleted_at'] !== null,
    ];
}

function product_input(array $body): array
{
    $name = trim((string) ($body['name'] ?? ''));
    $barcodeRaw = $body['barcode'] ?? null;
    $barcode = is_string($barcodeRaw) ? trim($barcodeRaw) : '';
    $price = $body['price'] ?? null;
    $stock = $body['stock'] ?? null;

    if ($name === '') {
        fail(400, 'Nama barang wajib diisi.');
    }
    if (strlen($name) > 190) {
        fail(400, 'Nama barang maksimal 190 karakter.');
    }
    if (strlen($barcode) > 100) {
        fail(400, 'Barcode maksimal 100 karakter.');
    }
    if (!is_numeric($price) || (float) $price < 0) {
        fail(400, 'Harga jual tidak valid.');
    }
    if ((float) $price > 999999999999.99) {
        fail(400, 'Harga jual terlalu besar.');
    }
    if (!is_numeric($stock) || (float) $stock < 0) {
        fail(400, 'Stok tidak valid.');
    }
    if ((float) $stock > 99999999999.999) {
        fail(400, 'Stok terlalu besar.');
    }

    return [
        'name' => $name,
        'barcode' => $barcode === '' ? null : $barcode,
        'price' => round((float) $price, 2),
        'stock' => round((float) $stock, 3),
    ];
}

function input_uuid(array $body): string
{
    $uuid = trim((string) ($body['uuid'] ?? ''));
    if ($uuid === '') {
        return uuid_v4();
    }
    if (!preg_match('/^[A-Za-z0-9._-]{8,36}$/', $uuid)) {
        fail(400, 'ID barang (uuid) tidak valid.');
    }
    return $uuid;
}

function handle_product_write_error(PDOException $e): void
{
    $sqlState = (string) $e->getCode();
    $driverCode = $e->errorInfo[1] ?? null;
    if ($sqlState === '23000' || $driverCode === 1062 || $driverCode === 19) {
        fail(409, 'Barcode sudah dipakai barang lain.', 'barcode_used');
    }
    throw $e;
}

function find_product_by_id(PDO $pdo, int $storeId, int $id): ?array
{
    $stmt = $pdo->prepare(
        'SELECT id, uuid, name, barcode, price, stock, updated_at, deleted_at
         FROM products WHERE store_id = ? AND id = ?'
    );
    $stmt->execute([$storeId, $id]);
    $row = $stmt->fetch();
    return $row === false ? null : $row;
}

function find_product_by_uuid(PDO $pdo, int $storeId, string $uuid): ?array
{
    $stmt = $pdo->prepare(
        'SELECT id, uuid, name, barcode, price, stock, updated_at, deleted_at
         FROM products WHERE store_id = ? AND uuid = ?'
    );
    $stmt->execute([$storeId, $uuid]);
    $row = $stmt->fetch();
    return $row === false ? null : $row;
}

if ($method === 'GET') {
    $sinceRaw = $_GET['since'] ?? null;
    if ($sinceRaw !== null && trim((string) $sinceRaw) !== '') {
        $ts = strtotime((string) $sinceRaw);
        if ($ts === false) {
            fail(400, 'Parameter since tidak valid.');
        }
        $stmt = $pdo->prepare(
            'SELECT id, uuid, name, barcode, price, stock, updated_at, deleted_at
             FROM products WHERE store_id = ? AND updated_at > ?
             ORDER BY updated_at, id'
        );
        $stmt->execute([$storeId, gmdate('Y-m-d H:i:s', $ts)]);
    } else {
        $stmt = $pdo->prepare(
            'SELECT id, uuid, name, barcode, price, stock, updated_at, deleted_at
             FROM products WHERE store_id = ? AND deleted_at IS NULL
             ORDER BY name, id'
        );
        $stmt->execute([$storeId]);
    }
    respond(200, array_map('product_out', $stmt->fetchAll()));
}

if ($method === 'POST') {
    $body = json_body();
    $in = product_input($body);
    $uuid = input_uuid($body);
    $now = now_utc();

    $existing = find_product_by_uuid($pdo, $storeId, $uuid);
    try {
        if ($existing !== null) {
            $pdo->prepare(
                'UPDATE products SET name = ?, barcode = ?, price = ?, stock = ?, updated_at = ?, deleted_at = NULL
                 WHERE id = ? AND store_id = ?'
            )->execute([$in['name'], $in['barcode'], $in['price'], $in['stock'], $now, $existing['id'], $storeId]);
            $id = (int) $existing['id'];
            $status = 200;
        } else {
            $pdo->prepare(
                'INSERT INTO products (store_id, uuid, name, barcode, price, stock, created_at, updated_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
            )->execute([$storeId, $uuid, $in['name'], $in['barcode'], $in['price'], $in['stock'], $now, $now]);
            $id = (int) $pdo->lastInsertId();
            $status = 201;
        }
    } catch (PDOException $e) {
        handle_product_write_error($e);
    }
    respond($status, product_out(find_product_by_id($pdo, $storeId, $id)));
}

if ($method === 'PUT') {
    $body = json_body();
    $id = (int) ($body['id'] ?? 0);
    $uuid = trim((string) ($body['uuid'] ?? ''));

    $row = null;
    if ($uuid !== '') {
        $row = find_product_by_uuid($pdo, $storeId, $uuid);
    } elseif ($id > 0) {
        $row = find_product_by_id($pdo, $storeId, $id);
    } else {
        fail(400, 'Barang tidak ditemukan.');
    }
    if ($row === null || $row['deleted_at'] !== null) {
        fail(404, 'Barang tidak ditemukan.', 'product_not_found');
    }

    $in = product_input($body);
    try {
        $pdo->prepare(
            'UPDATE products SET name = ?, barcode = ?, price = ?, stock = ?, updated_at = ?
             WHERE id = ? AND store_id = ?'
        )->execute([$in['name'], $in['barcode'], $in['price'], $in['stock'], now_utc(), $row['id'], $storeId]);
    } catch (PDOException $e) {
        handle_product_write_error($e);
    }
    respond(200, product_out(find_product_by_id($pdo, $storeId, (int) $row['id'])));
}

if ($method === 'DELETE') {
    $id = (int) ($_GET['id'] ?? 0);
    $uuid = trim((string) ($_GET['uuid'] ?? ''));

    $row = null;
    if ($uuid !== '') {
        $row = find_product_by_uuid($pdo, $storeId, $uuid);
    } elseif ($id > 0) {
        $row = find_product_by_id($pdo, $storeId, $id);
    } else {
        fail(400, 'Barang tidak ditemukan.');
    }
    if ($row === null) {
        fail(404, 'Barang tidak ditemukan.', 'product_not_found');
    }
    if ($row['deleted_at'] === null) {
        $now = now_utc();
        $pdo->prepare('UPDATE products SET deleted_at = ?, updated_at = ? WHERE id = ? AND store_id = ?')
            ->execute([$now, $now, $row['id'], $storeId]);
    }
    respond(200, ['ok' => true]);
}

fail(405, 'Metode tidak didukung.');
