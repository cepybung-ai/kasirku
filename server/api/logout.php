<?php
// POST /logout.php  (header Authorization: Bearer ...)  ->  hapus token
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'Metode tidak didukung.');
}

$token = bearer_token();
if ($token !== null) {
    db()->prepare('DELETE FROM tokens WHERE token_hash = ?')
        ->execute([hash('sha256', $token)]);
}

respond(200, ['ok' => true]);
