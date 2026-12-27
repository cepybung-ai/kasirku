<?php
// GET /status.php
// Status paket, masa trial/langganan, daftar perangkat, dan identitas login.
// Boleh dipanggil walau cloud sudah kedaluwarsa (supaya aplikasi tahu harus offline).
require __DIR__ . '/_bootstrap.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    fail(405, 'Metode tidak didukung.');
}

$auth = require_auth();
$pdo = db();

respond(200, array_merge([
    'role' => $auth['role'],
    'user' => [
        'id' => $auth['user_id'],
        'name' => $auth['name'],
        'email' => $auth['email'],
        'phone' => $auth['phone'],
        'username' => $auth['username'],
    ],
], store_context($pdo, $auth['store_id'], $auth['device_id'])));
