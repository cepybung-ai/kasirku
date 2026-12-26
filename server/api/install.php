<?php
// Buka file ini sekali di browser untuk membuat tabel database dan akun admin.
// Alamat: https://domainanda.com/api/install.php
// Setelah berhasil, HAPUS file install.php dari server.
require __DIR__ . '/_bootstrap.php';

/** Perintah SQL untuk membuat tabel. */
function schema_statements(bool $sqlite): array
{
    if ($sqlite) {
        return [
            'CREATE TABLE IF NOT EXISTS users (id INTEGER PRIMARY KEY AUTOINCREMENT, email TEXT NOT NULL UNIQUE, password_hash TEXT NOT NULL, created_at TEXT NOT NULL)',
            'CREATE TABLE IF NOT EXISTS tokens (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL, token_hash TEXT NOT NULL UNIQUE, expires_at TEXT NOT NULL)',
            'CREATE TABLE IF NOT EXISTS products (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, barcode TEXT UNIQUE, price REAL NOT NULL DEFAULT 0, stock REAL NOT NULL DEFAULT 0, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)',
            'CREATE TABLE IF NOT EXISTS sales (id INTEGER PRIMARY KEY AUTOINCREMENT, created_at TEXT NOT NULL, total REAL NOT NULL DEFAULT 0, paid REAL NOT NULL DEFAULT 0, change_amount REAL NOT NULL DEFAULT 0, cashier_id INTEGER)',
            'CREATE TABLE IF NOT EXISTS sale_items (id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER, name TEXT NOT NULL, price REAL NOT NULL DEFAULT 0, qty REAL NOT NULL DEFAULT 0, subtotal REAL NOT NULL DEFAULT 0)',
        ];
    }

    return [
        'CREATE TABLE IF NOT EXISTS users (
            id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            email VARCHAR(190) NOT NULL,
            password_hash VARCHAR(255) NOT NULL,
            created_at DATETIME NOT NULL,
            PRIMARY KEY (id),
            UNIQUE KEY users_email_unique (email)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',

        'CREATE TABLE IF NOT EXISTS tokens (
            id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            user_id BIGINT UNSIGNED NOT NULL,
            token_hash CHAR(64) NOT NULL,
            expires_at DATETIME NOT NULL,
            PRIMARY KEY (id),
            UNIQUE KEY tokens_hash_unique (token_hash),
            KEY tokens_user_idx (user_id),
            CONSTRAINT tokens_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',

        'CREATE TABLE IF NOT EXISTS products (
            id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            name VARCHAR(190) NOT NULL,
            barcode VARCHAR(100) NULL,
            price DECIMAL(14,2) NOT NULL DEFAULT 0,
            stock DECIMAL(14,3) NOT NULL DEFAULT 0,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL,
            PRIMARY KEY (id),
            UNIQUE KEY products_barcode_unique (barcode)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',

        'CREATE TABLE IF NOT EXISTS sales (
            id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            created_at DATETIME NOT NULL,
            total DECIMAL(14,2) NOT NULL DEFAULT 0,
            paid DECIMAL(14,2) NOT NULL DEFAULT 0,
            change_amount DECIMAL(14,2) NOT NULL DEFAULT 0,
            cashier_id BIGINT UNSIGNED NULL,
            PRIMARY KEY (id),
            KEY sales_created_at_idx (created_at),
            CONSTRAINT sales_cashier_fk FOREIGN KEY (cashier_id) REFERENCES users (id) ON DELETE SET NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',

        'CREATE TABLE IF NOT EXISTS sale_items (
            id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            sale_id BIGINT UNSIGNED NOT NULL,
            product_id BIGINT UNSIGNED NULL,
            name VARCHAR(190) NOT NULL,
            price DECIMAL(14,2) NOT NULL DEFAULT 0,
            qty DECIMAL(14,3) NOT NULL DEFAULT 0,
            subtotal DECIMAL(14,2) NOT NULL DEFAULT 0,
            PRIMARY KEY (id),
            KEY sale_items_sale_idx (sale_id),
            CONSTRAINT sale_items_sale_fk FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE,
            CONSTRAINT sale_items_product_fk FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE SET NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',
    ];
}

$config = load_config();
$configuredKey = (string) ($config['setup_key'] ?? '');
$error = null;
$done = false;
$doneEmail = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $inputKey = (string) ($_POST['key'] ?? '');
    $email = strtolower(trim((string) ($_POST['email'] ?? '')));
    $password = (string) ($_POST['password'] ?? '');

    if ($configuredKey === '' || $configuredKey === 'ganti-dengan-kunci-rahasia-acak'
        || !hash_equals($configuredKey, $inputKey)) {
        $error = 'Kunci setup salah. Isi setup_key di config.php, lalu pakai kunci yang sama.';
    } elseif (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        $error = 'Email tidak valid.';
    } elseif (strlen($password) < 6) {
        $error = 'Password minimal 6 karakter.';
    } else {
        $pdo = db();
        foreach (schema_statements(is_sqlite($pdo)) as $sql) {
            $pdo->exec($sql);
        }
        $stmt = $pdo->prepare('SELECT id FROM users WHERE email = ?');
        $stmt->execute([$email]);
        $existing = $stmt->fetch();
        $hash = password_hash($password, PASSWORD_DEFAULT);
        if ($existing) {
            $pdo->prepare('UPDATE users SET password_hash = ? WHERE id = ?')
                ->execute([$hash, $existing['id']]);
        } else {
            $pdo->prepare('INSERT INTO users (email, password_hash, created_at) VALUES (?, ?, ?)')
                ->execute([$email, $hash, gmdate('Y-m-d H:i:s')]);
        }
        $done = true;
        $doneEmail = $email;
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
<title>Pasang KasirKu</title>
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
<h1>Pasang KasirKu</h1>
<?php if ($done): ?>
  <div class="ok">
    <strong>Selesai.</strong> Tabel database sudah dibuat dan akun <strong><?= $esc($doneEmail) ?></strong> sudah aktif.
  </div>
  <p class="note">Penting: hapus file <code>install.php</code> dari server sekarang.
  Lalu buka aplikasi KasirKu, isi alamat server <code>https://domainanda.com/api</code>, dan masuk dengan akun tadi.</p>
<?php else: ?>
  <p class="note">Halaman ini membuat tabel database dan satu akun untuk masuk ke aplikasi.
  Jalankan sekali saja, lalu hapus file ini dari server.</p>
  <?php if ($error !== null): ?><div class="error"><?= $esc($error) ?></div><?php endif; ?>
  <form method="post" action="install.php">
    <label for="key">Kunci setup (setup_key di config.php)</label>
    <input id="key" name="key" type="password" required>
    <label for="email">Email akun</label>
    <input id="email" name="email" type="email" required>
    <label for="password">Password (minimal 6 karakter)</label>
    <input id="password" name="password" type="password" minlength="6" required>
    <button type="submit">Pasang sekarang</button>
  </form>
<?php endif; ?>
</body>
</html>
