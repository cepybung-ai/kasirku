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

    // Kunci rahasia untuk membuka install.php dan admin_codes.php.
    // Ganti dengan teks acak panjang (contoh: hasil dari password manager).
    'setup_key' => 'ganti-dengan-kunci-rahasia-acak',

    // Lama sesi login di HP (hari).
    'token_days' => 90,

    // Lama trial cloud untuk toko baru (hari).
    'trial_days' => 14,

    // Masa tenggang setelah langganan habis; cloud masih aktif (hari).
    'grace_days' => 7,

    // Batas perangkat per toko untuk trial/Pro (bisa ditimpa per kode lisensi).
    'device_limit' => 2,

    // Data cloud toko kedaluwarsa disimpan berapa hari sebelum dibersihkan.
    // Pembersihan dilakukan terpisah (cron), bukan oleh API.
    'data_retention_days' => 180,
];
