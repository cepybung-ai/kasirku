<?php
// Pembuat kode lisensi (aktivasi cloud).
// - Web: buka di browser, masukkan setup_key dari config.php.
// - CLI: php admin_codes.php <plan_code> <durasi_hari> <jumlah> [device_limit|-] [catatan]
declare(strict_types=1);

/** Buat sejumlah kode lisensi, simpan hash-nya, kembalikan kode asli. */
function generate_codes(
    PDO $pdo,
    string $planCode,
    int $durationDays,
    int $count,
    ?int $deviceLimit,
    ?string $note
): array {
    $planCode = trim($planCode);
    if ($planCode === '' || strlen($planCode) > 20) {
        throw new InvalidArgumentException('Kode paket wajib diisi (maksimal 20 karakter).');
    }
    if ($durationDays < 1 || $durationDays > 3650) {
        throw new InvalidArgumentException('Durasi hari harus 1-3650.');
    }
    if ($count < 1 || $count > 100) {
        throw new InvalidArgumentException('Jumlah kode harus 1-100.');
    }
    if ($deviceLimit !== null && ($deviceLimit < 1 || $deviceLimit > 50)) {
        throw new InvalidArgumentException('Batas perangkat harus 1-50.');
    }
    if ($note !== null && strlen($note) > 190) {
        throw new InvalidArgumentException('Catatan maksimal 190 karakter.');
    }

    $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    $insert = $pdo->prepare(
        'INSERT INTO license_codes (code_hash, plan_code, duration_days, device_limit, note, created_at)
         VALUES (?, ?, ?, ?, ?, ?)'
    );
    $codes = [];
    while (count($codes) < $count) {
        $raw = '';
        for ($i = 0; $i < 12; $i++) {
            $raw .= $alphabet[random_int(0, strlen($alphabet) - 1)];
        }
        $code = 'KSK-' . substr($raw, 0, 4) . '-' . substr($raw, 4, 4) . '-' . substr($raw, 8, 4);
        try {
            $insert->execute([
                hash('sha256', $code),
                $planCode,
                $durationDays,
                $deviceLimit,
                $note,
                gmdate('Y-m-d H:i:s'),
            ]);
        } catch (PDOException $e) {
            $driverCode = $e->errorInfo[1] ?? null;
            if ((string) $e->getCode() === '23000' || $driverCode === 1062 || $driverCode === 19) {
                continue; // tabrakan acak, coba lagi
            }
            throw $e;
        }
        $codes[] = $code;
    }
    return $codes;
}

if (PHP_SAPI === 'cli') {
    require __DIR__ . '/_bootstrap.php';
    if ($argc < 4) {
        fwrite(STDERR, "Pemakaian: php admin_codes.php <plan_code> <durasi_hari> <jumlah> [device_limit|-] [catatan]\n");
        exit(1);
    }
    $planCode = (string) $argv[1];
    $days = (int) $argv[2];
    $count = (int) $argv[3];
    $deviceLimit = (isset($argv[4]) && $argv[4] !== '' && $argv[4] !== '-') ? (int) $argv[4] : null;
    $note = isset($argv[5]) && $argv[5] !== '' ? (string) $argv[5] : null;
    try {
        $codes = generate_codes(db(), $planCode, $days, $count, $deviceLimit, $note);
    } catch (Throwable $e) {
        fwrite(STDERR, $e->getMessage() . "\n");
        exit(1);
    }
    foreach ($codes as $code) {
        echo $code . "\n";
    }
    exit(0);
}

require __DIR__ . '/_bootstrap.php';
$config = load_config();
$configuredKey = (string) ($config['setup_key'] ?? '');
$error = null;
$codes = null;
$summary = null;

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $inputKey = (string) ($_POST['key'] ?? '');
    if ($configuredKey === '' || $configuredKey === 'ganti-dengan-kunci-rahasia-acak'
        || !hash_equals($configuredKey, $inputKey)) {
        $error = 'Kunci setup salah.';
    } else {
        try {
            $planCode = trim((string) ($_POST['plan_code'] ?? ''));
            $days = (int) ($_POST['duration_days'] ?? 0);
            $count = (int) ($_POST['count'] ?? 1);
            $devRaw = trim((string) ($_POST['device_limit'] ?? ''));
            $deviceLimit = $devRaw === '' ? null : (int) $devRaw;
            $noteRaw = trim((string) ($_POST['note'] ?? ''));
            $note = $noteRaw === '' ? null : $noteRaw;
            $codes = generate_codes(db(), $planCode, $days, $count, $deviceLimit, $note);
            $summary = [
                'plan_code' => $planCode,
                'duration_days' => $days,
                'device_limit' => $deviceLimit,
            ];
        } catch (Throwable $e) {
            $error = $e->getMessage();
        }
    }
}

header('Content-Type: text/html; charset=utf-8');
$esc = function (string $text): string {
    return htmlspecialchars($text, ENT_QUOTES, 'UTF-8');
};
?>
<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Kode Lisensi KasirKu Cloud</title>
<style>
  body { font-family: system-ui, sans-serif; max-width: 540px; margin: 32px auto; padding: 0 16px; color: #1f2937; }
  h1 { font-size: 22px; }
  label { display: block; margin-top: 14px; font-size: 14px; }
  input { width: 100%; box-sizing: border-box; padding: 10px 12px; margin-top: 4px; font-size: 16px; border: 1px solid #9ca3af; border-radius: 8px; }
  button { margin-top: 20px; width: 100%; padding: 12px; font-size: 16px; border: 0; border-radius: 8px; background: #0e7490; color: #fff; }
  .error { margin-top: 16px; padding: 10px 12px; background: #fee2e2; border-radius: 8px; }
  .ok { margin-top: 16px; padding: 12px; background: #dcfce7; border-radius: 8px; }
  .codes { margin-top: 14px; padding: 12px; background: #f1f5f9; border-radius: 8px; font-family: monospace; font-size: 15px; line-height: 1.7; user-select: all; }
  .note { font-size: 13px; color: #6b7280; }
</style>
</head>
<body>
<h1>Kode Lisensi KasirKu Cloud</h1>
<p class="note">Buat kode aktivasi untuk pembeli. Kode hanya ditampilkan sekali di sini
(yang disimpan di database hanya hash-nya), jadi salin dan kirim ke pembeli.
Pembeli memasukkan kode di aplikasi menu <strong>Perpanjang / Aktivasi Cloud</strong>.</p>

<?php if ($error !== null): ?><div class="error"><?= $esc($error) ?></div><?php endif; ?>

<?php if ($codes !== null): ?>
  <div class="ok">
    <strong><?= count($codes) ?> kode dibuat.</strong>
    Paket <code><?= $esc($summary['plan_code']) ?></code>,
    <?= (int) $summary['duration_days'] ?> hari<?php if ($summary['device_limit'] !== null): ?>,
    batas perangkat <?= (int) $summary['device_limit'] ?><?php endif; ?>.
  </div>
  <div class="codes"><?php foreach ($codes as $code): ?><?= $esc($code) ?><br><?php endforeach; ?></div>
<?php endif; ?>

<form method="post" action="admin_codes.php">
  <label for="key">Kunci setup (setup_key di config.php)</label>
  <input id="key" name="key" type="password" required>

  <label for="plan_code">Kode paket (contoh: 1m, 3m, 12m)</label>
  <input id="plan_code" name="plan_code" type="text" required maxlength="20" value="12m">

  <label for="duration_days">Durasi aktif (hari; 30 = 1 bulan, 365 = 1 tahun)</label>
  <input id="duration_days" name="duration_days" type="number" min="1" max="3650" required value="365">

  <label for="count">Jumlah kode</label>
  <input id="count" name="count" type="number" min="1" max="100" required value="1">

  <label for="device_limit">Batas perangkat (opsional; kosongkan = tetap 2)</label>
  <input id="device_limit" name="device_limit" type="number" min="1" max="50">

  <label for="note">Catatan (opsional)</label>
  <input id="note" name="note" type="text" maxlength="190">

  <button type="submit">Buat kode</button>
</form>
</body>
</html>
