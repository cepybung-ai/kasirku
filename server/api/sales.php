<?php
// GET /sales.php?from=<ISO UTC>&to=<ISO UTC>
// Daftar penjualan toko pada rentang waktu [from, to) beserta rincian barangnya.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    fail(405, 'Metode tidak didukung.');
}
$auth = require_cloud();
$storeId = $auth['store_id'];

$fromRaw = trim((string) ($_GET['from'] ?? ''));
$toRaw = trim((string) ($_GET['to'] ?? ''));
$from = $fromRaw === '' ? false : strtotime($fromRaw);
$to = $toRaw === '' ? false : strtotime($toRaw);
if ($from === false || $to === false || $to <= $from) {
    fail(400, 'Rentang tanggal tidak valid.');
}

$pdo = db();
$stmt = $pdo->prepare(
    'SELECT id, uuid, created_at, total, paid, change_amount
     FROM sales
     WHERE store_id = ? AND created_at >= ? AND created_at < ?
     ORDER BY created_at DESC, id DESC'
);
$stmt->execute([$storeId, gmdate('Y-m-d H:i:s', $from), gmdate('Y-m-d H:i:s', $to)]);
$sales = $stmt->fetchAll();
if (count($sales) === 0) {
    respond(200, []);
}

$saleIds = array_map(function ($sale) {
    return (int) $sale['id'];
}, $sales);
$itemsBySale = sale_items_for($pdo, $storeId, $saleIds);

$out = [];
foreach ($sales as $sale) {
    $id = (int) $sale['id'];
    $out[] = [
        'id' => $id,
        'uuid' => $sale['uuid'],
        'created_at' => iso_utc($sale['created_at']),
        'total' => (float) $sale['total'],
        'paid' => (float) $sale['paid'],
        'change_amount' => (float) $sale['change_amount'],
        'items' => $itemsBySale[$id] ?? [],
    ];
}

respond(200, $out);
