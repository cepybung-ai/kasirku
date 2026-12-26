<?php
// Barang:
//   GET    /products.php                 -> daftar semua barang
//   POST   /products.php  {name, barcode, price, stock} -> tambah
//   PUT    /products.php  {id, name, barcode, price, stock} -> ubah
//   DELETE /products.php?id=123          -> hapus
require __DIR__ . '/_bootstrap.php';

require_auth();
$pdo = db();
$method = $_SERVER['REQUEST_METHOD'];

/** Ubah baris database menjadi bentuk JSON untuk aplikasi. */
function product_out(array $row): array
{
    return [
        'id' => (int) $row['id'],
        'name' => $row['name'],
        'barcode' => $row['barcode'],
        'price' => (float) $row['price'],
        'stock' => (float) $row['stock'],
    ];
}

/** Periksa isian barang dari aplikasi. */
function product_input(array $body): array
{
    $name = trim((string) ($body['name'] ?? ''));
    $barcode = $body['barcode'] ?? null;
    $barcode = is_string($barcode) ? trim($barcode) : '';
    $price = $body['price'] ?? null;
    $stock = $body['stock'] ?? null;

    if ($name === '') {
        fail(400, 'Nama barang wajib diisi.');
    }
    if (!is_numeric($price) || (float) $price < 0) {
        fail(400, 'Harga jual tidak valid.');
    }
    if (!is_numeric($stock) || (float) $stock < 0) {
        fail(400, 'Stok tidak valid.');
    }

    return [
        'name' => $name,
        'barcode' => $barcode === '' ? null : $barcode,
        'price' => round((float) $price, 2),
        'stock' => round((float) $stock, 3),
    ];
}

/** Barcode ganda -> pesan yang jelas. Selain itu lempar ulang. */
function handle_write_error(PDOException $e): void
{
    $code = $e->errorInfo[1] ?? null;
    if ($code === 1062 || $code === 19 || (string) $e->getCode() === '23000') {
        fail(409, 'Barcode sudah dipakai barang lain.');
    }
    throw $e;
}

function find_product(PDO $pdo, int $id): ?array
{
    $stmt = $pdo->prepare('SELECT id, name, barcode, price, stock FROM products WHERE id = ?');
    $stmt->execute([$id]);
    $row = $stmt->fetch();
    return $row === false ? null : $row;
}

if ($method === 'GET') {
    $rows = $pdo->query('SELECT id, name, barcode, price, stock FROM products ORDER BY name, id')->fetchAll();
    respond(200, array_map('product_out', $rows));
}

if ($method === 'POST') {
    $in = product_input(json_body());
    $now = gmdate('Y-m-d H:i:s');
    try {
        $pdo->prepare('INSERT INTO products (name, barcode, price, stock, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)')
            ->execute([$in['name'], $in['barcode'], $in['price'], $in['stock'], $now, $now]);
    } catch (PDOException $e) {
        handle_write_error($e);
    }
    $row = find_product($pdo, (int) $pdo->lastInsertId());
    respond(201, product_out($row));
}

if ($method === 'PUT') {
    $body = json_body();
    $id = (int) ($body['id'] ?? 0);
    if ($id <= 0) {
        fail(400, 'Barang tidak ditemukan.');
    }
    $in = product_input($body);
    try {
        $pdo->prepare('UPDATE products SET name = ?, barcode = ?, price = ?, stock = ?, updated_at = ? WHERE id = ?')
            ->execute([$in['name'], $in['barcode'], $in['price'], $in['stock'], gmdate('Y-m-d H:i:s'), $id]);
    } catch (PDOException $e) {
        handle_write_error($e);
    }
    $row = find_product($pdo, $id);
    if ($row === null) {
        fail(404, 'Barang tidak ditemukan.');
    }
    respond(200, product_out($row));
}

if ($method === 'DELETE') {
    $id = (int) ($_GET['id'] ?? 0);
    if ($id <= 0) {
        fail(400, 'Barang tidak ditemukan.');
    }
    $pdo->beginTransaction();
    // Riwayat penjualan tetap tersimpan, hanya tautan ke barang yang dilepas.
    $pdo->prepare('UPDATE sale_items SET product_id = NULL WHERE product_id = ?')->execute([$id]);
    $pdo->prepare('DELETE FROM products WHERE id = ?')->execute([$id]);
    $pdo->commit();
    respond(200, ['ok' => true]);
}

fail(405, 'Metode tidak didukung.');
