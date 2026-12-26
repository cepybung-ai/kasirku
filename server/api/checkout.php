<?php
// POST /checkout.php  {items: [{product_id, qty}], paid}
// Cek stok, kurangi stok, dan simpan penjualan dalam satu transaksi database.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}
$user = require_auth();

$body = json_body();
$items = $body['items'] ?? null;
$paid = $body['paid'] ?? null;
if (!is_array($items) || count($items) === 0) {
    fail(400, 'Keranjang kosong.');
}
if (!is_numeric($paid) || (float) $paid < 0) {
    fail(400, 'Jumlah bayar tidak valid.');
}

// Gabungkan barang dengan id sama, lalu urutkan id supaya urutan kunci baris
// selalu sama (mencegah deadlock bila 2 kasir menjual bersamaan).
$qtyById = [];
foreach ($items as $item) {
    if (!is_array($item)) {
        fail(400, 'Data keranjang tidak valid.');
    }
    $productId = (int) ($item['product_id'] ?? 0);
    $qty = $item['qty'] ?? null;
    if ($productId <= 0 || !is_numeric($qty) || (float) $qty <= 0) {
        fail(400, 'Jumlah barang tidak valid.');
    }
    $qtyById[$productId] = round(($qtyById[$productId] ?? 0) + (float) $qty, 3);
}
ksort($qtyById);

$pdo = db();
$sqlite = is_sqlite($pdo);
$paid = round((float) $paid, 2);
$pdo->beginTransaction();

try {
    $total = 0.0;
    $lines = [];

    foreach ($qtyById as $productId => $qty) {
        $sql = 'SELECT id, name, price, stock FROM products WHERE id = ?' . ($sqlite ? '' : ' FOR UPDATE');
        $stmt = $pdo->prepare($sql);
        $stmt->execute([$productId]);
        $product = $stmt->fetch();
        if ($product === false) {
            throw new DomainException('Ada barang yang sudah dihapus. Muat ulang data barang.');
        }
        if ((float) $product['stock'] + 1e-9 < $qty) {
            throw new DomainException(sprintf(
                'Stok %s tidak cukup (sisa %s).',
                $product['name'],
                format_qty((float) $product['stock'])
            ));
        }
        $subtotal = round((float) $product['price'] * $qty, 2);
        $total = round($total + $subtotal, 2);
        $lines[] = ['product' => $product, 'qty' => $qty, 'subtotal' => $subtotal];
    }

    if ($paid + 1e-9 < $total) {
        throw new DomainException('Uang diterima kurang dari total.');
    }
    $change = round($paid - $total, 2);
    $now = gmdate('Y-m-d H:i:s');

    $pdo->prepare('INSERT INTO sales (created_at, total, paid, change_amount, cashier_id) VALUES (?, ?, ?, ?, ?)')
        ->execute([$now, $total, $paid, $change, $user['id']]);
    $saleId = (int) $pdo->lastInsertId();

    $insertItem = $pdo->prepare('INSERT INTO sale_items (sale_id, product_id, name, price, qty, subtotal) VALUES (?, ?, ?, ?, ?, ?)');
    $updateStock = $pdo->prepare('UPDATE products SET stock = stock - ?, updated_at = ? WHERE id = ?');

    foreach ($lines as $line) {
        $product = $line['product'];
        $insertItem->execute([
            $saleId,
            (int) $product['id'],
            $product['name'],
            (float) $product['price'],
            $line['qty'],
            $line['subtotal'],
        ]);
        $updateStock->execute([$line['qty'], $now, (int) $product['id']]);
    }

    $pdo->commit();
} catch (DomainException $e) {
    $pdo->rollBack();
    fail(400, $e->getMessage());
} catch (Throwable $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    throw $e;
}

respond(200, [
    'id' => $saleId,
    'created_at' => gmdate('c', strtotime($now . ' UTC')),
    'total' => $total,
    'paid' => $paid,
    'change' => $change,
]);
