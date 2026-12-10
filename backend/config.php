<?php
declare(strict_types=1);

function database_connection(): PDO
{
    $host = getenv('RONGSOKKU_DB_HOST') ?: '127.0.0.1';
    $database = getenv('RONGSOKKU_DB_NAME') ?: 'rongsokku_mobile';
    $user = getenv('RONGSOKKU_DB_USER') ?: 'root';
    $password = getenv('RONGSOKKU_DB_PASSWORD') ?: '';
    $dsn = "mysql:host={$host};dbname={$database};charset=utf8mb4";

    return new PDO($dsn, $user, $password, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
}
