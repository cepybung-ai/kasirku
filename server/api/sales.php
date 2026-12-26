<?php
// GET /sales.php?from=<ISO UTC>&to=<ISO UTC>
// Daftar penjualan pada rentang waktu [from, to) beserta rincian barangnya.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    fail(405, 'Metode tidak didukung.');
}
require_auth();

$from = strtotime((string) ($_GET['from'] ?? ''));
$to = strtotime((string) ($_GET['to'] ?? ''));
if ($from === false || $to === false || $to <= $from) {
    fail(400, 'Rentang tanggal tidak valid.');
}

$pdo = db();
$stmt = $pdo->prepare(
    'SELECT id, created_at, total, paid, change_amount
     FROM sales
     WHERE created_at >= ? AND created_at < ?
     ORDER BY created_at DESC, id DESC'
);
$stmt->execute([gmdate('Y-m-d H:i:s', $from), gmdate('Y-m-d H:i:s', $to)]);
$sales = $stmt->fetchAll();
if (count($sales) === 0) {
    respond(200, []);
}

$saleIds = array_map(function ($sale) {
    return (int) $sale['id'];
}, $sales);
$placeholders = implode(',', array_fill(0, count($saleIds), '?'));
$itemStmt = $pdo->prepare(
    "SELECT sale_id, product_id, name, price, qty, subtotal
     FROM sale_items WHERE sale_id IN ($placeholders) ORDER BY id"
);
$itemStmt->execute($saleIds);

$itemsBySale = [];
foreach ($itemStmt->fetchAll() as $item) {
    $saleKey = (int) $item['sale_id'];
    $itemsBySale[$saleKey][] = [
        'product_id' => $item['product_id'] === null ? null : (int) $item['product_id'],
        'name' => $item['name'],
        'price' => (float) $item['price'],
        'qty' => (float) $item['qty'],
        'subtotal' => (float) $item['subtotal'],
    ];
}

$out = [];
foreach ($sales as $sale) {
    $id = (int) $sale['id'];
    $out[] = [
        'id' => $id,
        'created_at' => str_replace(' ', 'T', $sale['created_at']) . 'Z',
        'total' => (float) $sale['total'],
        'paid' => (float) $sale['paid'],
        'change_amount' => (float) $sale['change_amount'],
        'items' => $itemsBySale[$id] ?? [],
    ];
}

respond(200, $out);
