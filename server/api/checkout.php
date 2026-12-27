<?php
// POST /checkout.php
// Body: {uuid?, items: [{product_uuid|product_id, qty}], paid}
// Cek stok, kurangi stok, dan simpan penjualan dalam satu transaksi database.
// uuid opsional dari aplikasi untuk idempotensi sinkronisasi: bila uuid yang
// sama dikirim ulang, penjualan lama yang dikembalikan (tidak dobel).
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}
$auth = require_cloud();
$pdo = db();
$storeId = $auth['store_id'];

$body = json_body();
$items = $body['items'] ?? null;
$paidRaw = $body['paid'] ?? null;
if (!is_array($items) || count($items) === 0) {
    fail(400, 'Keranjang kosong.');
}
if (!is_numeric($paidRaw) || (float) $paidRaw < 0) {
    fail(400, 'Jumlah bayar tidak valid.');
}

$saleUuid = trim((string) ($body['uuid'] ?? ''));
if ($saleUuid !== '' && !preg_match('/^[A-Za-z0-9._-]{8,36}$/', $saleUuid)) {
    fail(400, 'ID transaksi (uuid) tidak valid.');
}

// Waktu transaksi dari HP (penting untuk penjualan offline yang disinkronkan).
$saleCreatedAt = null;
$createdRaw = trim((string) ($body['created_at'] ?? ''));
if ($createdRaw !== '') {
    $createdTs = strtotime($createdRaw);
    if ($createdTs === false) {
        fail(400, 'Waktu transaksi tidak valid.');
    }
    if ($createdTs > time() + 86400) {
        fail(400, 'Waktu transaksi tidak boleh di masa depan.');
    }
    $saleCreatedAt = gmdate('Y-m-d H:i:s', $createdTs);
}

$parsedItems = [];
foreach ($items as $item) {
    if (!is_array($item)) {
        fail(400, 'Data keranjang tidak valid.');
    }
    $qtyRaw = $item['qty'] ?? null;
    if (!is_numeric($qtyRaw)) {
        fail(400, 'Jumlah barang tidak valid.');
    }
    $qty = round((float) $qtyRaw, 3);
    if ($qty <= 0) {
        fail(400, 'Jumlah barang tidak valid.');
    }

    $productUuid = trim((string) ($item['product_uuid'] ?? $item['uuid'] ?? ''));
    if ($productUuid !== '') {
        $parsedItems[] = ['uuid' => $productUuid, 'qty' => $qty];
    } else {
        $productId = (int) ($item['product_id'] ?? 0);
        if ($productId <= 0) {
            fail(400, 'Barang di keranjang tidak valid.');
        }
        $parsedItems[] = ['id' => $productId, 'qty' => $qty];
    }
}

$paid = round((float) $paidRaw, 2);

// Idempotensi: transaksi dengan uuid sama sudah pernah tersimpan.
if ($saleUuid !== '') {
    $existingId = find_sale_id_by_uuid($pdo, $storeId, $saleUuid);
    if ($existingId !== null) {
        respond(200, sale_response($pdo, $storeId, $existingId));
    }
}

$sqlite = is_sqlite($pdo);
$pdo->beginTransaction();
try {
    // Kumpulkan id produk (tanpa lock) lalu kunci semua baris terurut id
    // supaya dua kasir yang menjual bersamaan tidak saling deadlock.
    $qtyById = [];
    foreach ($parsedItems as $item) {
        if (isset($item['uuid'])) {
            $stmt = $pdo->prepare(
                'SELECT id FROM products WHERE store_id = ? AND uuid = ? AND deleted_at IS NULL'
            );
            $stmt->execute([$storeId, $item['uuid']]);
        } else {
            $stmt = $pdo->prepare(
                'SELECT id FROM products WHERE store_id = ? AND id = ? AND deleted_at IS NULL'
            );
            $stmt->execute([$storeId, $item['id']]);
        }
        $productId = $stmt->fetchColumn();
        if ($productId === false) {
            throw new DomainException('Ada barang yang sudah dihapus. Muat ulang data barang.');
        }
        $productId = (int) $productId;
        $qtyById[$productId] = round(($qtyById[$productId] ?? 0) + $item['qty'], 3);
    }
    if (count($qtyById) === 0) {
        throw new DomainException('Keranjang kosong.');
    }
    ksort($qtyById);
    foreach ($qtyById as $qty) {
        if ($qty <= 0) {
            throw new DomainException('Jumlah barang tidak valid.');
        }
    }

    $ids = array_keys($qtyById);
    $placeholders = implode(',', array_fill(0, count($ids), '?'));
    $lockSql = 'SELECT id, uuid, name, price, stock, deleted_at FROM products
                WHERE store_id = ? AND id IN (' . $placeholders . ')
                ORDER BY id' . ($sqlite ? '' : ' FOR UPDATE');
    $stmt = $pdo->prepare($lockSql);
    $stmt->execute(array_merge([$storeId], $ids));
    $rows = [];
    foreach ($stmt->fetchAll() as $row) {
        $rows[(int) $row['id']] = $row;
    }

    $total = 0.0;
    $lines = [];
    foreach ($qtyById as $productId => $qty) {
        if (!isset($rows[$productId]) || $rows[$productId]['deleted_at'] !== null) {
            throw new DomainException('Ada barang yang sudah dihapus. Muat ulang data barang.');
        }
        $product = $rows[$productId];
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
    $now = now_utc();
    $createdAt = $saleCreatedAt ?? $now;
    if ($saleUuid === '') {
        $saleUuid = uuid_v4();
    }

    $pdo->prepare(
        'INSERT INTO sales (store_id, uuid, created_at, updated_at, total, paid, change_amount, cashier_id)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    )->execute([$storeId, $saleUuid, $createdAt, $now, $total, $paid, $change, $auth['user_id']]);
    $saleId = (int) $pdo->lastInsertId();

    $insertItem = $pdo->prepare(
        'INSERT INTO sale_items (sale_id, product_id, name, price, qty, subtotal) VALUES (?, ?, ?, ?, ?, ?)'
    );
    $updateStock = $pdo->prepare(
        'UPDATE products SET stock = stock - ?, updated_at = ? WHERE id = ? AND store_id = ?'
    );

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
        $updateStock->execute([$line['qty'], $now, (int) $product['id'], $storeId]);
    }

    $pdo->commit();
} catch (DomainException $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    fail(400, $e->getMessage());
} catch (Throwable $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    // Balapan dua permintaan dengan uuid sama: kembalikan yang sudah tersimpan.
    if ($e instanceof PDOException && $saleUuid !== '') {
        $existingId = find_sale_id_by_uuid($pdo, $storeId, $saleUuid);
        if ($existingId !== null) {
            respond(200, sale_response($pdo, $storeId, $existingId));
        }
    }
    throw $e;
}

respond(200, sale_response($pdo, $storeId, $saleId));
