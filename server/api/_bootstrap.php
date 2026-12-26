<?php
// Kode bersama untuk semua file API: database, jawaban JSON, dan login.
declare(strict_types=1);

ini_set('display_errors', '0');
date_default_timezone_set('UTC');

set_exception_handler(function (Throwable $e): void {
    error_log('KasirKu: ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
    if (!headers_sent()) {
        http_response_code(500);
        header('Content-Type: application/json; charset=utf-8');
    }
    echo json_encode(['error' => 'Terjadi kesalahan pada server.'], JSON_UNESCAPED_UNICODE);
});

/** Kirim jawaban error lalu berhenti. */
function fail(int $status, string $message): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(['error' => $message], JSON_UNESCAPED_UNICODE);
    exit;
}

/** Kirim jawaban sukses JSON lalu berhenti. */
function respond(int $status, $data): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}

/** Baca config.php. Untuk pengujian lokal, env KASIRKU_DB_DSN bisa menimpa DSN. */
function load_config(): array
{
    static $config = null;
    if ($config !== null) {
        return $config;
    }
    $file = __DIR__ . '/config.php';
    if (!is_file($file)) {
        fail(500, 'Server belum diatur: file config.php belum ada.');
    }
    $config = require $file;
    if (!is_array($config) || empty($config['db']['dsn'])) {
        fail(500, 'File config.php belum lengkap.');
    }
    $dsn = getenv('KASIRKU_DB_DSN');
    if ($dsn !== false && $dsn !== '') {
        $config['db']['dsn'] = $dsn;
        $config['db']['user'] = (string) (getenv('KASIRKU_DB_USER') ?: '');
        $config['db']['pass'] = (string) (getenv('KASIRKU_DB_PASS') ?: '');
    }
    return $config;
}

function db(): PDO
{
    static $pdo = null;
    if ($pdo instanceof PDO) {
        return $pdo;
    }
    $config = load_config();
    try {
        $pdo = new PDO($config['db']['dsn'], $config['db']['user'], $config['db']['pass'], [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
        if ($pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'mysql') {
            // Semua waktu disimpan dalam UTC.
            $pdo->exec("SET time_zone = '+00:00'");
        } elseif ($pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'sqlite') {
            // SQLite mematikan foreign key secara bawaan; aktifkan agar sama dengan MySQL.
            $pdo->exec('PRAGMA foreign_keys = ON');
        }
    } catch (PDOException $e) {
        error_log('KasirKu DB: ' . $e->getMessage());
        fail(500, 'Server tidak dapat terhubung ke database. Periksa config.php.');
    }
    return $pdo;
}

function is_sqlite(PDO $pdo): bool
{
    return $pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'sqlite';
}

/** Isi permintaan berupa JSON. */
function json_body(): array
{
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') {
        return [];
    }
    $data = json_decode($raw, true);
    if (!is_array($data)) {
        fail(400, 'Format data tidak valid.');
    }
    return $data;
}

/** Ambil token "Authorization: Bearer ..." dari header. */
function bearer_token(): ?string
{
    $header = '';
    if (!empty($_SERVER['HTTP_AUTHORIZATION'])) {
        $header = $_SERVER['HTTP_AUTHORIZATION'];
    } elseif (!empty($_SERVER['REDIRECT_HTTP_AUTHORIZATION'])) {
        $header = $_SERVER['REDIRECT_HTTP_AUTHORIZATION'];
    } elseif (function_exists('getallheaders')) {
        foreach (getallheaders() as $name => $value) {
            if (strtolower((string) $name) === 'authorization') {
                $header = (string) $value;
            }
        }
    }
    if (preg_match('/Bearer\s+(\S+)/i', $header, $match)) {
        return $match[1];
    }
    return null;
}

/** Pastikan pengguna sudah login. Kembalikan baris pengguna (id, email). */
function require_auth(): array
{
    $token = bearer_token();
    if ($token === null) {
        fail(401, 'Anda belum masuk.');
    }
    $pdo = db();
    $stmt = $pdo->prepare(
        'SELECT u.id, u.email, t.expires_at
         FROM tokens t JOIN users u ON u.id = t.user_id
         WHERE t.token_hash = ?'
    );
    $stmt->execute([hash('sha256', $token)]);
    $row = $stmt->fetch();
    if (!$row || strtotime($row['expires_at'] . ' UTC') < time()) {
        fail(401, 'Sesi berakhir. Silakan masuk lagi.');
    }
    return $row;
}

/** 10.0 -> "10", 0.5 -> "0.5" */
function format_qty(float $n): string
{
    $text = rtrim(rtrim(number_format($n, 3, '.', ''), '0'), '.');
    return $text === '' ? '0' : $text;
}
