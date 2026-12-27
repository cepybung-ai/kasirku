<?php
// Buka file ini sekali di browser untuk membuat semua tabel database.
// Alamat: https://domainanda.com/api/install.php
// Setelah berhasil, HAPUS file install.php dari server.
// Akun toko dibuat lewat trial.php (dari aplikasi), bukan di sini.
require __DIR__ . '/_bootstrap.php';

/** Pecah file .sql menjadi perintah-perintah SQL. */
function schema_statements(string $file): array
{
    if (!is_file($file)) {
        fail(500, 'File skema tidak ditemukan: ' . basename($file));
    }
    $sql = '';
    foreach (file($file) as $line) {
        if (preg_match('/^\s*--/', $line)) {
            continue; // buang baris komentar
        }
        $sql .= $line;
    }
    $statements = [];
    foreach (explode(';', $sql) as $part) {
        $part = trim($part);
        if ($part !== '') {
            $statements[] = $part;
        }
    }
    return $statements;
}

$config = load_config();
$configuredKey = (string) ($config['setup_key'] ?? '');
$error = null;
$done = false;

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $inputKey = (string) ($_POST['key'] ?? '');
    if ($configuredKey === '' || $configuredKey === 'ganti-dengan-kunci-rahasia-acak'
        || !hash_equals($configuredKey, $inputKey)) {
        $error = 'Kunci setup salah. Isi setup_key di config.php, lalu pakai kunci yang sama.';
    } else {
        try {
            $pdo = db();
            $schemaFile = is_sqlite($pdo) ? __DIR__ . '/schema.sqlite.sql' : __DIR__ . '/schema.sql';
            foreach (schema_statements($schemaFile) as $statement) {
                $pdo->exec($statement);
            }
            $done = true;
        } catch (Throwable $e) {
            error_log('KasirKu install: ' . $e->getMessage());
            $error = 'Gagal membuat tabel: ' . $e->getMessage();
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
<title>Pasang KasirKu Cloud</title>
<style>
  body { font-family: system-ui, sans-serif; max-width: 460px; margin: 32px auto; padding: 0 16px; color: #1f2937; }
  h1 { font-size: 22px; }
  label { display: block; margin-top: 14px; font-size: 14px; }
  input { width: 100%; box-sizing: border-box; padding: 10px 12px; margin-top: 4px; font-size: 16px; border: 1px solid #9ca3af; border-radius: 8px; }
  button { margin-top: 20px; width: 100%; padding: 12px; font-size: 16px; border: 0; border-radius: 8px; background: #0e7490; color: #fff; }
  .error { margin-top: 16px; padding: 10px 12px; background: #fee2e2; border-radius: 8px; }
  .ok { margin-top: 16px; padding: 12px; background: #dcfce7; border-radius: 8px; }
  .note { font-size: 13px; color: #6b7280; }
</style>
</head>
<body>
<h1>Pasang KasirKu Cloud</h1>
<?php if ($done): ?>
  <div class="ok"><strong>Selesai.</strong> Semua tabel database sudah dibuat.</div>
  <p class="note">Penting: hapus file <code>install.php</code> dari server sekarang.
  Akun toko dibuat dari aplikasi lewat menu coba trial cloud (14 hari), atau untuk pengujian
  lewat endpoint <code>trial.php</code>.</p>
<?php else: ?>
  <p class="note">Halaman ini membuat semua tabel database multi-tenant yang dipakai
  KasirKu Cloud. Jalankan sekali saja, lalu hapus file ini dari server.</p>
  <?php if ($error !== null): ?><div class="error"><?= $esc($error) ?></div><?php endif; ?>
  <form method="post" action="install.php">
    <label for="key">Kunci setup (setup_key di config.php)</label>
    <input id="key" name="key" type="password" required>
    <button type="submit">Pasang sekarang</button>
  </form>
<?php endif; ?>
</body>
</html>
