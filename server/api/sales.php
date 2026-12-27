<?php
// GET /sales.php
// - Laporan: ?from=<ISO>&to=<ISO>  (penjualan pada rentang created_at [from, to))
// - Sinkronisasi: ?since=<ISO>     (penjualan yang tersimpan/berubah setelah waktu itu,
//                                   berdasarkan updated_at; termasuk penjualan offline
//                                   yang baru disinkronkan meski tanggal transaksinya lama)
// Parameter from/to dan since boleh digabung.
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    fail(405, 'Metode tidak didukung.');
}
$auth = require_cloud();
$storeId = $auth['store_id'];

$fromRaw = trim((string) ($_GET['from'] ?? ''));
$toRaw = trim((string) ($_GET['to'] ?? ''));
$sinceRaw = trim((string) ($_GET['since'] ?? ''));

if ($fromRaw === '' && $toRaw === '' && $sinceRaw === '') {
    fail(400, 'Rentang tanggal atau parameter since wajib diisi.');
}

$where = ['store_id = ?'];
$params = [$storeId];

if ($fromRaw !== '' || $toRaw !== '') {
    $from = $fromRaw === '' ? false : strtotime($fromRaw);
    $to = $toRaw === '' ? false : strtotime($toRaw);
    if ($from === false || $to === false || $to <= $from) {
        fail(400, 'Rentang tanggal tidak valid.');
    }
    $where[] = 'created_at >= ?';
    $params[] = gmdate('Y-m-d H:i:s', $from);
    $where[] = 'created_at < ?';
    $params[] = gmdate('Y-m-d H:i:s', $to);
}

if ($sinceRaw !== '') {
    $since = strtotime($sinceRaw);
    if ($since === false) {
        fail(400, 'Parameter since tidak valid.');
    }
    $where[] = 'updated_at > ?';
    $params[] = gmdate('Y-m-d H:i:s', $since);
}

$order = ($sinceRaw !== '' && $fromRaw === '' && $toRaw === '')
    ? 'ORDER BY updated_at, id'
    : 'ORDER BY created_at DESC, id DESC';

$pdo = db();
$stmt = $pdo->prepare(
    'SELECT id, uuid, created_at, updated_at, total, paid, change_amount
     FROM sales
     WHERE ' . implode(' AND ', $where) . '
     ' . $order
);
$stmt->execute($params);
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
        'updated_at' => iso_utc($sale['updated_at']),
        'total' => (float) $sale['total'],
        'paid' => (float) $sale['paid'],
        'change_amount' => (float) $sale['change_amount'],
        'items' => $itemsBySale[$id] ?? [],
    ];
}

respond(200, $out);
