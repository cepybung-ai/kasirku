<?php
// Salin file ini menjadi config.php, lalu isi dengan data dari cPanel.
// Jangan pernah mengunggah config.php ke GitHub (sudah ada di .gitignore).
return [
    // Database MySQL yang dibuat di cPanel > MySQL Databases.
    // Ganti nama_database, nama_user, dan password_database.
    'db' => [
        'dsn'  => 'mysql:host=localhost;dbname=nama_database;charset=utf8mb4',
        'user' => 'nama_user',
        'pass' => 'password_database',
    ],

    // Kunci rahasia untuk membuka install.php.
    // Ganti dengan teks acak panjang (contoh: hasil dari password manager).
    'setup_key' => 'ganti-dengan-kunci-rahasia-acak',

    // Lama sesi login di HP (hari).
    'token_days' => 90,
];
