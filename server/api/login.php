<?php
// POST /login.php  {email, password}  ->  {token, expires_at, email}
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}

$body = json_body();
$email = strtolower(trim((string) ($body['email'] ?? '')));
$password = (string) ($body['password'] ?? '');
if ($email === '' || $password === '') {
    fail(400, 'Email dan password wajib diisi.');
}

$pdo = db();
$stmt = $pdo->prepare('SELECT id, email, password_hash FROM users WHERE email = ?');
$stmt->execute([$email]);
$user = $stmt->fetch();

if (!$user || !password_verify($password, $user['password_hash'])) {
    usleep(300000); // perlambat percobaan menebak password
    fail(401, 'Email atau password salah.');
}

$config = load_config();
$days = max(1, (int) ($config['token_days'] ?? 90));
$token = bin2hex(random_bytes(32));
$expiresTs = time() + $days * 86400;

// Simpan hash token, bukan token aslinya.
$pdo->prepare('INSERT INTO tokens (user_id, token_hash, expires_at) VALUES (?, ?, ?)')
    ->execute([$user['id'], hash('sha256', $token), gmdate('Y-m-d H:i:s', $expiresTs)]);
$pdo->prepare('DELETE FROM tokens WHERE expires_at < ?')
    ->execute([gmdate('Y-m-d H:i:s')]);

respond(200, [
    'token' => $token,
    'expires_at' => gmdate('c', $expiresTs),
    'email' => $user['email'],
]);
