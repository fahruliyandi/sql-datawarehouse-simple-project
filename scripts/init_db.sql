/*
=============================================================
Membuat Database dan Schema
=============================================================
PostgreSQL 13 ke atas.
Tujuan script:
    Script ini membuat database baru bernama 'datawarehouse'.
    Kalau database itu sudah ada, database lama dihapus dulu
    lalu dibuat ulang dari awal. Setelah itu, script membuat
    tiga schema di dalamnya: 'bronze', 'silver', dan 'gold',
    sesuai lapisan Medallion Architecture.

PERINGATAN:
    Menjalankan script ini akan menghapus seluruh database
    'datawarehouse' beserta semua datanya secara permanen.
    Pastikan sudah ada backup sebelum menjalankannya.

Cara menjalankan:
    Bagian 1 dijalankan saat terhubung ke database lain
    (misalnya 'postgres'). Bagian 2 dijalankan setelah
    pindah ke database 'datawarehouse'.
=============================================================
*/

-- ===== Bagian 1: Membuat database =====

-- Hapus database 'datawarehouse' kalau sudah ada.
-- WITH (FORCE) memutus semua koneksi yang masih terbuka ke database itu,
DROP DATABASE IF EXISTS datawarehouse WITH (FORCE);

-- Buat database baru yang masih kosong.
CREATE DATABASE datawarehouse;

-- Pindah ke database baru (perintah psql).
\c datawarehouse

-- ===== Bagian 2: Membuat schema =====

-- Schema bronze menyimpan data mentah apa adanya dari sumber.
CREATE SCHEMA IF NOT EXISTS bronze;

-- Schema silver menyimpan data yang sudah dibersihkan dan distandarkan.
CREATE SCHEMA IF NOT EXISTS silver;

-- Schema gold menyimpan data siap pakai untuk laporan dan analisis.
CREATE SCHEMA IF NOT EXISTS gold;
