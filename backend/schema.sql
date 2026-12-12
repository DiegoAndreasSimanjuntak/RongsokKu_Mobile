CREATE DATABASE IF NOT EXISTS rongsokku_mobile
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE rongsokku_mobile;

CREATE TABLE IF NOT EXISTS users (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  email VARCHAR(190) NOT NULL UNIQUE,
  phone VARCHAR(32) NOT NULL DEFAULT '',
  role ENUM('warga', 'pengepul', 'admin') NOT NULL DEFAULT 'warga',
  status ENUM('active', 'pending', 'inactive') NOT NULL DEFAULT 'active',
  password_hash VARCHAR(255) NOT NULL,
  avatar_image VARCHAR(255) NOT NULL DEFAULT '',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS addresses (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  label VARCHAR(32) NOT NULL,
  detail VARCHAR(255) NOT NULL,
  kelurahan VARCHAR(120) NOT NULL,
  kecamatan VARCHAR(120) NOT NULL,
  patokan VARCHAR(255) NOT NULL DEFAULT '',
  is_primary TINYINT(1) NOT NULL DEFAULT 0,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS materials (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  category VARCHAR(60) NOT NULL,
  emoji VARCHAR(16) NOT NULL DEFAULT '♻️',
  price_min INT UNSIGNED NOT NULL,
  price_max INT UNSIGNED NOT NULL,
  index_price INT UNSIGNED NOT NULL,
  CONSTRAINT chk_materials_prices
    CHECK (price_min > 0 AND price_min <= index_price AND index_price <= price_max)
);

CREATE TABLE IF NOT EXISTS material_price_history (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  material_id BIGINT UNSIGNED NOT NULL,
  index_price INT UNSIGNED NOT NULL,
  recorded_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_material_price_history_material_recorded (material_id, recorded_at),
  FOREIGN KEY (material_id) REFERENCES materials(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS collectors (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL UNIQUE,
  name VARCHAR(150) NOT NULL,
  owner VARCHAR(120) NOT NULL,
  phone VARCHAR(32) NOT NULL DEFAULT '',
  address VARCHAR(255) NOT NULL DEFAULT '',
  district VARCHAR(120) NOT NULL DEFAULT '',
  open_time VARCHAR(8) NOT NULL DEFAULT '07.00',
  close_time VARCHAR(8) NOT NULL DEFAULT '17.00',
  accepted_categories JSON NOT NULL,
  distance_km DECIMAL(8,2) NOT NULL DEFAULT 0,
  rating DECIMAL(3,2) NOT NULL DEFAULT 0,
  transaction_count INT UNSIGNED NOT NULL DEFAULT 0,
  is_open TINYINT(1) NOT NULL DEFAULT 1,
  is_verified TINYINT(1) NOT NULL DEFAULT 0,
  review_note VARCHAR(255) NOT NULL DEFAULT '',
  ktp_image VARCHAR(255) NOT NULL DEFAULT '',
  shop_image VARCHAR(255) NOT NULL DEFAULT '',
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS collector_prices (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  collector_id BIGINT UNSIGNED NOT NULL,
  material_id BIGINT UNSIGNED NOT NULL,
  price INT UNSIGNED NOT NULL,
  UNIQUE KEY uq_collector_material (collector_id, material_id),
  FOREIGN KEY (collector_id) REFERENCES collectors(id) ON DELETE CASCADE,
  FOREIGN KEY (material_id) REFERENCES materials(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS pickup_requests (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  code VARCHAR(32) NOT NULL UNIQUE,
  user_id BIGINT UNSIGNED NOT NULL,
  collector_id BIGINT UNSIGNED NULL,
  status ENUM('menunggu', 'dijadwalkan', 'dijemput', 'ditimbang', 'selesai', 'dibatalkan')
    NOT NULL DEFAULT 'menunggu',
  pickup_date DATE NOT NULL,
  time_slot VARCHAR(32) NOT NULL,
  scheduled_at DATETIME NULL,
  picked_at DATETIME NULL,
  weighed_at DATETIME NULL,
  completed_at DATETIME NULL,
  cancelled_by VARCHAR(16) NULL,
  address JSON NOT NULL,
  notes TEXT NOT NULL,
  cancel_reason VARCHAR(255) NOT NULL DEFAULT '',
  items JSON NOT NULL,
  estimated_weight DECIMAL(10,2) NOT NULL DEFAULT 0,
  estimated_total INT UNSIGNED NOT NULL DEFAULT 0,
  final_weight DECIMAL(10,2) NULL,
  final_total INT UNSIGNED NULL,
  photo_image VARCHAR(255) NOT NULL DEFAULT '',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id),
  FOREIGN KEY (collector_id) REFERENCES collectors(id),
  CONSTRAINT chk_pickup_requests_estimated_weight CHECK (estimated_weight >= 1)
);

CREATE TABLE IF NOT EXISTS transactions (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  request_id BIGINT UNSIGNED NOT NULL UNIQUE,
  status VARCHAR(32) NOT NULL DEFAULT 'selesai',
  final_weight DECIMAL(10,2) NOT NULL DEFAULT 0,
  final_total INT UNSIGNED NOT NULL DEFAULT 0,
  commission INT UNSIGNED NOT NULL DEFAULT 0,
  details JSON NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (request_id) REFERENCES pickup_requests(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS topups (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  code VARCHAR(32) NOT NULL UNIQUE,
  collector_id BIGINT UNSIGNED NOT NULL,
  amount INT UNSIGNED NOT NULL,
  sender VARCHAR(150) NOT NULL,
  status ENUM('menunggu', 'disetujui', 'ditolak') NOT NULL DEFAULT 'menunggu',
  note VARCHAR(255) NOT NULL DEFAULT '',
  proof_image VARCHAR(255) NOT NULL DEFAULT '',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (collector_id) REFERENCES collectors(id)
);

CREATE TABLE IF NOT EXISTS disputes (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  code VARCHAR(32) NOT NULL UNIQUE,
  request_id BIGINT UNSIGNED NOT NULL,
  complaint TEXT NOT NULL,
  collector_note TEXT NOT NULL,
  resolution VARCHAR(64) NOT NULL DEFAULT '',
  penalty TINYINT(1) NOT NULL DEFAULT 0,
  status VARCHAR(32) NOT NULL DEFAULT 'menunggu',
  FOREIGN KEY (request_id) REFERENCES pickup_requests(id)
);

SET @schema_v2_ddl = IF(
  (SELECT IS_NULLABLE FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
     AND COLUMN_NAME = 'collector_id') = 'NO',
  'ALTER TABLE pickup_requests MODIFY collector_id BIGINT UNSIGNED NULL',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

SET @schema_v2_ddl = IF(
  LOCATE(
    '''dijemput''',
    (SELECT COLUMN_TYPE FROM information_schema.COLUMNS
     WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
       AND COLUMN_NAME = 'status')
  ) = 0,
  'ALTER TABLE pickup_requests MODIFY status ENUM(''menunggu'',''dijadwalkan'',''dijemput'',''ditimbang'',''selesai'',''dibatalkan'') NOT NULL DEFAULT ''menunggu''',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

SET @schema_v2_ddl = IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
     AND COLUMN_NAME = 'scheduled_at') = 0,
  'ALTER TABLE pickup_requests ADD COLUMN scheduled_at DATETIME NULL',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

SET @schema_v2_ddl = IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
     AND COLUMN_NAME = 'picked_at') = 0,
  'ALTER TABLE pickup_requests ADD COLUMN picked_at DATETIME NULL',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

SET @schema_v2_ddl = IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
     AND COLUMN_NAME = 'weighed_at') = 0,
  'ALTER TABLE pickup_requests ADD COLUMN weighed_at DATETIME NULL',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

SET @schema_v2_ddl = IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
     AND COLUMN_NAME = 'completed_at') = 0,
  'ALTER TABLE pickup_requests ADD COLUMN completed_at DATETIME NULL',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

SET @schema_v2_ddl = IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pickup_requests'
     AND COLUMN_NAME = 'cancelled_by') = 0,
  'ALTER TABLE pickup_requests ADD COLUMN cancelled_by VARCHAR(16) NULL',
  'SELECT 1'
);
PREPARE schema_v2_stmt FROM @schema_v2_ddl;
EXECUTE schema_v2_stmt;
DEALLOCATE PREPARE schema_v2_stmt;

INSERT INTO materials (name, category, emoji, price_min, price_max, index_price)
SELECT seed.name, seed.category, seed.emoji, seed.price_min, seed.price_max,
       seed.index_price
FROM (
  SELECT 'Kardus' AS name, 'Kertas' AS category, '📄' AS emoji,
         1800 AS price_min, 2600 AS price_max, 2400 AS index_price
  UNION ALL SELECT 'Koran', 'Kertas', '📰', 2000, 3000, 2700
  UNION ALL SELECT 'HVS / Buku', 'Kertas', '📚', 2500, 3500, 3100
  UNION ALL SELECT 'Botol PET', 'Plastik', '🧴', 3500, 5000, 4100
  UNION ALL SELECT 'Plastik Keras', 'Plastik', '🪣', 2000, 3200, 2600
  UNION ALL SELECT 'Besi', 'Logam', '🔩', 4500, 6000, 5300
  UNION ALL SELECT 'Aluminium', 'Logam', '🥫', 10000, 14000, 12000
  UNION ALL SELECT 'Botol Kaca', 'Kaca', '🍾', 300, 700, 500
) AS seed
WHERE NOT EXISTS (
  SELECT 1 FROM materials existing WHERE existing.name = seed.name
);

INSERT INTO material_price_history (material_id, index_price, recorded_at)
SELECT material.id,
       CASE
         WHEN periods.days_ago = 0 THEN material.index_price
         WHEN MOD(CRC32(CONCAT(material.name, periods.days_ago)), 2) = 0
           THEN ROUND(material.index_price * (
             100 + MOD(CRC32(CONCAT(material.name, periods.days_ago)), 6) + 1
           ) / 100)
         ELSE ROUND(material.index_price * (
           100 - MOD(CRC32(CONCAT(material.name, periods.days_ago)), 6) - 1
         ) / 100)
       END,
       DATE_SUB(CURDATE(), INTERVAL periods.days_ago DAY)
FROM materials AS material
CROSS JOIN (
  SELECT 0 AS days_ago
  UNION ALL SELECT 7
  UNION ALL SELECT 14
  UNION ALL SELECT 21
  UNION ALL SELECT 28
) AS periods
WHERE material.name IN (
  'Kardus', 'Koran', 'HVS / Buku', 'Botol PET', 'Plastik Keras',
  'Besi', 'Aluminium', 'Botol Kaca'
)
  AND NOT EXISTS (
  SELECT 1 FROM material_price_history existing
  WHERE existing.material_id = material.id
    AND DATE(existing.recorded_at) = DATE_SUB(CURDATE(), INTERVAL periods.days_ago DAY)
);

UPDATE material_price_history AS history
JOIN materials AS material ON material.id = history.material_id
SET history.index_price = material.index_price
WHERE DATE(history.recorded_at) = CURDATE()
  AND material.name IN (
    'Kardus', 'Koran', 'HVS / Buku', 'Botol PET', 'Plastik Keras',
    'Besi', 'Aluminium', 'Botol Kaca'
  )
  AND history.index_price <> material.index_price;

-- Demo account credentials are reserved for local testing.
INSERT IGNORE INTO users (name, email, phone, role, status, password_hash)
VALUES
  ('Siti Aminah (Demo)', 'demo.warga@rongsokku.test', '081234567890',
   'warga', 'active',
   '$2y$12$XhOg2DmUOLr6DQbt5yGfEeRz0068pK0O73f16Je69R5v3AsSc.Tzm'),
  ('Budi Santoso (Demo)', 'demo.pengepul@rongsokku.test', '081234567891',
   'pengepul', 'active',
   '$2y$12$XhOg2DmUOLr6DQbt5yGfEeRz0068pK0O73f16Je69R5v3AsSc.Tzm'),
  ('Admin RongsokKu (Demo)', 'demo.admin@rongsokku.test', '081234567892',
   'admin', 'active',
   '$2y$12$XhOg2DmUOLr6DQbt5yGfEeRz0068pK0O73f16Je69R5v3AsSc.Tzm'),
  ('Rina Pratiwi (Demo)', 'demo.pengepul2@rongsokku.test', '081234567894',
   'pengepul', 'active',
   '$2y$12$XhOg2DmUOLr6DQbt5yGfEeRz0068pK0O73f16Je69R5v3AsSc.Tzm'),
  ('Dedi Kurniawan (Demo)', 'demo.pengepul3@rongsokku.test', '081234567895',
   'pengepul', 'active',
   '$2y$12$XhOg2DmUOLr6DQbt5yGfEeRz0068pK0O73f16Je69R5v3AsSc.Tzm'),
  ('Calon Pengepul (Demo)', 'demo.verifikasi@rongsokku.test', '081234567893',
   'pengepul', 'pending',
   '$2y$12$XhOg2DmUOLr6DQbt5yGfEeRz0068pK0O73f16Je69R5v3AsSc.Tzm');

SET @demo_warga_id = (
  SELECT id FROM users WHERE email = 'demo.warga@rongsokku.test' LIMIT 1
);
SET @demo_pengepul_user_id = (
  SELECT id FROM users WHERE email = 'demo.pengepul@rongsokku.test' LIMIT 1
);
SET @demo_pengepul_2_user_id = (
  SELECT id FROM users WHERE email = 'demo.pengepul2@rongsokku.test' LIMIT 1
);
SET @demo_pengepul_3_user_id = (
  SELECT id FROM users WHERE email = 'demo.pengepul3@rongsokku.test' LIMIT 1
);
SET @demo_verifikasi_user_id = (
  SELECT id FROM users WHERE email = 'demo.verifikasi@rongsokku.test' LIMIT 1
);

INSERT IGNORE INTO collectors (
  user_id, name, owner, phone, address, district, open_time, close_time,
  accepted_categories, distance_km, rating, transaction_count, is_open,
  is_verified, review_note
)
VALUES
  (@demo_pengepul_user_id, 'Lapak Hijau Karawang (Demo)', 'Budi Santoso',
   '081234567891', 'Jl. Tuparev No. 18', 'Karawang Barat', '07.00', '17.00',
   JSON_ARRAY('Kertas', 'Plastik', 'Logam', 'Kaca'), 1.20, 4.90, 12, 1, 1, ''),
  (@demo_pengepul_2_user_id, 'Lapak Berkah Karawang (Demo)', 'Rina Pratiwi',
   '081234567894', 'Jl. Johar No. 32', 'Karawang Timur', '08.00', '17.00',
   JSON_ARRAY('Kertas', 'Plastik', 'Elektronik'), 2.80, 4.70, 26, 1, 1, ''),
  (@demo_pengepul_3_user_id, 'Pengepul Mandiri Adiarsa (Demo)',
   'Dedi Kurniawan', '081234567895', 'Jl. Surotokunto No. 11',
   'Karawang Timur', '07.30', '16.30',
   JSON_ARRAY('Plastik', 'Logam', 'Kaca'), 4.10, 4.80, 8, 0, 1, ''),
  (@demo_verifikasi_user_id, 'Lapak Menunggu Verifikasi (Demo)',
   'Calon Pengepul', '081234567893', 'Jl. Adiarsa No. 5',
   'Karawang Barat', '08.00', '16.00', JSON_ARRAY('Kertas', 'Plastik'),
   2.40, 0, 0, 1, 0, '');

SET @demo_collector_id = (
  SELECT id FROM collectors WHERE user_id = @demo_pengepul_user_id LIMIT 1
);
SET @demo_collector_2_id = (
  SELECT id FROM collectors WHERE user_id = @demo_pengepul_2_user_id LIMIT 1
);
SET @demo_collector_3_id = (
  SELECT id FROM collectors WHERE user_id = @demo_pengepul_3_user_id LIMIT 1
);
SET @demo_cardboard_id = (
  SELECT MIN(id) FROM materials WHERE name = 'Kardus'
);
SET @demo_pet_id = (
  SELECT MIN(id) FROM materials WHERE name = 'Botol PET'
);
SET @demo_koran_id = (
  SELECT MIN(id) FROM materials WHERE name = 'Koran'
);

INSERT IGNORE INTO addresses (
  user_id, label, detail, kelurahan, kecamatan, patokan, is_primary
)
SELECT @demo_warga_id, 'Rumah', 'Jl. Tuparev No. 21, RT 03/RW 05',
       'Adiarsa Timur', 'Karawang Barat', 'Pagar hijau dekat masjid', 1
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM addresses
  WHERE user_id = @demo_warga_id AND label = 'Rumah'
    AND detail = 'Jl. Tuparev No. 21, RT 03/RW 05'
);

INSERT IGNORE INTO collector_prices (collector_id, material_id, price)
SELECT @demo_collector_id, material.id,
       CASE material.name
         WHEN 'Kardus' THEN 2500
         WHEN 'Koran' THEN 2800
         WHEN 'HVS / Buku' THEN 3200
         WHEN 'Botol PET' THEN 4000
         WHEN 'Plastik Keras' THEN 2700
         WHEN 'Besi' THEN 5500
         WHEN 'Aluminium' THEN 12500
         WHEN 'Botol Kaca' THEN 550
       END
FROM materials AS material;

INSERT IGNORE INTO collector_prices (collector_id, material_id, price)
SELECT @demo_collector_2_id, material.id,
       CASE material.name
         WHEN 'Kardus' THEN 2400
         WHEN 'Koran' THEN 2900
         WHEN 'HVS / Buku' THEN 3300
         WHEN 'Botol PET' THEN 4500
         WHEN 'Plastik Keras' THEN 3000
         WHEN 'Besi' THEN 5200
         WHEN 'Aluminium' THEN 13000
         WHEN 'Botol Kaca' THEN 600
       END
FROM materials AS material;

INSERT IGNORE INTO collector_prices (collector_id, material_id, price)
SELECT @demo_collector_3_id, material.id,
       CASE material.name
         WHEN 'Kardus' THEN 2000
         WHEN 'Koran' THEN 2300
         WHEN 'HVS / Buku' THEN 2800
         WHEN 'Botol PET' THEN 4800
         WHEN 'Plastik Keras' THEN 3100
         WHEN 'Besi' THEN 5800
         WHEN 'Aluminium' THEN 13500
         WHEN 'Botol Kaca' THEN 650
       END
FROM materials AS material;

INSERT INTO pickup_requests (
  code, user_id, collector_id, status, pickup_date, time_slot, address,
  notes, cancel_reason, items, estimated_weight, estimated_total,
  final_weight, final_total
)
SELECT
  'DEMO-RSK-WAIT-001', @demo_warga_id, @demo_collector_id, 'menunggu',
  DATE_ADD(CURDATE(), INTERVAL 1 DAY), '09.00–11.00',
  JSON_OBJECT('label', 'Rumah', 'detail', 'Jl. Tuparev No. 21, RT 03/RW 05',
              'kelurahan', 'Adiarsa Timur', 'kecamatan', 'Karawang Barat',
              'patokan', 'Pagar hijau dekat masjid'),
  'Data contoh permintaan baru.', '', JSON_ARRAY(
    JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                'emoji', '📄', 'price', 2500, 'weight_kg', 10,
                'actual_kg', NULL),
    JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                'emoji', '🧴', 'price', 4000, 'weight_kg', 2,
                'actual_kg', NULL)
  ), 12, 33000, NULL, NULL
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM pickup_requests WHERE code = 'DEMO-RSK-WAIT-001'
);

INSERT INTO pickup_requests (
  code, user_id, collector_id, status, pickup_date, time_slot, address,
  notes, cancel_reason, items, estimated_weight, estimated_total,
  final_weight, final_total
)
SELECT
  'DEMO-RSK-SCALE-001', @demo_warga_id, @demo_collector_id, 'ditimbang',
  CURDATE(), '09.00–11.00',
  JSON_OBJECT('label', 'Rumah', 'detail', 'Jl. Tuparev No. 21, RT 03/RW 05',
              'kelurahan', 'Adiarsa Timur', 'kecamatan', 'Karawang Barat',
              'patokan', 'Pagar hijau dekat masjid'),
  'Data contoh menunggu konfirmasi hasil timbang.', '', JSON_ARRAY(
    JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                'emoji', '📄', 'price', 2500, 'weight_kg', 10,
                'actual_kg', 8.6),
    JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                'emoji', '🧴', 'price', 4000, 'weight_kg', 2,
                'actual_kg', 2.8)
  ), 12, 33000, 11.4, 32700
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM pickup_requests WHERE code = 'DEMO-RSK-SCALE-001'
);

INSERT INTO pickup_requests (
  code, user_id, collector_id, status, pickup_date, time_slot, address,
  notes, cancel_reason, items, estimated_weight, estimated_total,
  final_weight, final_total
)
SELECT
  'DEMO-RSK-DONE-001', @demo_warga_id, @demo_collector_id, 'selesai',
  DATE_SUB(CURDATE(), INTERVAL 2 DAY), '13.00–15.00',
  JSON_OBJECT('label', 'Rumah', 'detail', 'Jl. Tuparev No. 21, RT 03/RW 05',
              'kelurahan', 'Adiarsa Timur', 'kecamatan', 'Karawang Barat',
              'patokan', 'Pagar hijau dekat masjid'),
  'Data contoh transaksi selesai.', '', JSON_ARRAY(
    JSON_OBJECT('material_id', @demo_koran_id, 'name', 'Koran',
                'emoji', '📰', 'price', 2800, 'weight_kg', 7.5,
                'actual_kg', 7.5)
  ), 8, 21000, 7.5, 21000
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM pickup_requests WHERE code = 'DEMO-RSK-DONE-001'
);

INSERT INTO pickup_requests (
  code, user_id, collector_id, status, pickup_date, time_slot, address,
  notes, cancel_reason, items, estimated_weight, estimated_total,
  final_weight, final_total
)
SELECT
  'DEMO-RSK-DISPUTE-001', @demo_warga_id, @demo_collector_id, 'ditimbang',
  DATE_SUB(CURDATE(), INTERVAL 1 DAY), '09.00–11.00',
  JSON_OBJECT('label', 'Rumah', 'detail', 'Jl. Tuparev No. 21, RT 03/RW 05',
              'kelurahan', 'Adiarsa Timur', 'kecamatan', 'Karawang Barat',
              'patokan', 'Pagar hijau dekat masjid'),
  'Data contoh untuk demonstrasi sengketa.', '', JSON_ARRAY(
    JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                'emoji', '📄', 'price', 2400, 'final_price', 1800,
                'weight_kg', 9.4, 'actual_kg', 9.4),
    JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                'emoji', '🧴', 'price', 4000, 'final_price', 3000,
                'weight_kg', 3.1, 'actual_kg', 3.1)
  ), 12.5, 34960, 12.5, 26220
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM pickup_requests WHERE code = 'DEMO-RSK-DISPUTE-001'
);

INSERT INTO pickup_requests (
  code, user_id, collector_id, status, pickup_date, time_slot, address,
  notes, cancel_reason, items, estimated_weight, estimated_total,
  final_weight, final_total
)
SELECT
  'DEMO-RSK-OPEN-001', @demo_warga_id, NULL, 'menunggu',
  DATE_ADD(CURDATE(), INTERVAL 1 DAY), '09.00–11.00',
  JSON_OBJECT('label', 'Rumah', 'detail', 'Jl. Tuparev No. 21, RT 03/RW 05',
              'kelurahan', 'Adiarsa Timur', 'kecamatan', 'Karawang Barat',
              'patokan', 'Pagar hijau dekat masjid'),
  'Data contoh permintaan terbuka.', '', JSON_ARRAY(
    JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                'emoji', '📄',
                'price', (SELECT index_price FROM materials WHERE id = @demo_cardboard_id),
                'weight_kg', 10, 'actual_kg', NULL),
    JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                'emoji', '🧴',
                'price', (SELECT index_price FROM materials WHERE id = @demo_pet_id),
                'weight_kg', 2, 'actual_kg', NULL)
  ), 12,
  10 * (SELECT index_price FROM materials WHERE id = @demo_cardboard_id)
    + 2 * (SELECT index_price FROM materials WHERE id = @demo_pet_id),
  NULL, NULL
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM pickup_requests WHERE code = 'DEMO-RSK-OPEN-001'
);

INSERT INTO pickup_requests (
  code, user_id, collector_id, status, pickup_date, time_slot, address,
  notes, cancel_reason, items, estimated_weight, estimated_total,
  final_weight, final_total
)
SELECT
  'DEMO-RSK-PICKUP-001', @demo_warga_id, @demo_collector_id, 'dijemput',
  CURDATE(), '09.00–11.00',
  JSON_OBJECT('label', 'Rumah', 'detail', 'Jl. Tuparev No. 21, RT 03/RW 05',
              'kelurahan', 'Adiarsa Timur', 'kecamatan', 'Karawang Barat',
              'patokan', 'Pagar hijau dekat masjid'),
  'Data contoh permintaan sedang dijemput.', '', JSON_ARRAY(
    JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                'emoji', '📄', 'price', 2500, 'weight_kg', 5,
                'actual_kg', NULL)
  ), 5, 12500, NULL, NULL
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM pickup_requests WHERE code = 'DEMO-RSK-PICKUP-001'
);

UPDATE pickup_requests
SET status = 'menunggu',
    collector_id = NULL,
    items = JSON_ARRAY(
      JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                  'emoji', '📄',
                  'price', (SELECT index_price FROM materials WHERE id = @demo_cardboard_id),
                  'weight_kg', 10, 'actual_kg', NULL),
      JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                  'emoji', '🧴',
                  'price', (SELECT index_price FROM materials WHERE id = @demo_pet_id),
                  'weight_kg', 2, 'actual_kg', NULL)
    ),
    estimated_weight = 12,
    estimated_total =
      10 * (SELECT index_price FROM materials WHERE id = @demo_cardboard_id)
        + 2 * (SELECT index_price FROM materials WHERE id = @demo_pet_id)
WHERE code = 'DEMO-RSK-OPEN-001'
  AND (
    status <> 'menunggu'
    OR collector_id IS NOT NULL
    OR estimated_weight <> 12
    OR estimated_total <>
      10 * (SELECT index_price FROM materials WHERE id = @demo_cardboard_id)
        + 2 * (SELECT index_price FROM materials WHERE id = @demo_pet_id)
    OR COALESCE(
      JSON_UNQUOTE(JSON_EXTRACT(items, '$[0].price')), ''
    ) <> CAST(
      (SELECT index_price FROM materials WHERE id = @demo_cardboard_id) AS CHAR
    )
    OR COALESCE(
      JSON_UNQUOTE(JSON_EXTRACT(items, '$[1].price')), ''
    ) <> CAST(
      (SELECT index_price FROM materials WHERE id = @demo_pet_id) AS CHAR
    )
    OR JSON_EXTRACT(items, '$[0].weight_kg') <> 10
    OR JSON_EXTRACT(items, '$[1].weight_kg') <> 2
    OR JSON_CONTAINS_PATH(items, 'one', '$[0].actual_kg', '$[1].actual_kg') = 0
    OR JSON_EXTRACT(items, '$[0].actual_kg') IS NULL
    OR JSON_EXTRACT(items, '$[1].actual_kg') IS NULL
    OR JSON_TYPE(JSON_EXTRACT(items, '$[0].actual_kg')) <> 'NULL'
    OR JSON_TYPE(JSON_EXTRACT(items, '$[1].actual_kg')) <> 'NULL'
  );

UPDATE pickup_requests
SET status = 'ditimbang',
    items = JSON_ARRAY(
      JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                  'emoji', '📄', 'price', 2400, 'final_price', 1800,
                  'weight_kg', 9.4, 'actual_kg', 9.4),
      JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                  'emoji', '🧴', 'price', 4000, 'final_price', 3000,
                  'weight_kg', 3.1, 'actual_kg', 3.1)
    )
WHERE code = 'DEMO-RSK-DISPUTE-001'
  AND status <> 'ditimbang';

UPDATE pickup_requests
SET items = JSON_ARRAY(
      JSON_OBJECT('material_id', @demo_cardboard_id, 'name', 'Kardus',
                  'emoji', '📄', 'price', 2500, 'weight_kg', 10,
                  'actual_kg', 8.6),
      JSON_OBJECT('material_id', @demo_pet_id, 'name', 'Botol PET',
                  'emoji', '🧴', 'price', 4000, 'weight_kg', 2,
                  'actual_kg', 2.8)
    ),
    scheduled_at = COALESCE(scheduled_at, TIMESTAMP(CURDATE(), '09:00:00')),
    picked_at = COALESCE(picked_at, TIMESTAMP(CURDATE(), '10:00:00')),
    weighed_at = COALESCE(weighed_at, TIMESTAMP(CURDATE(), '10:30:00'))
WHERE code = 'DEMO-RSK-SCALE-001'
  AND (
    JSON_EXTRACT(items, '$[0].weight_kg') <> 10
    OR JSON_EXTRACT(items, '$[0].actual_kg') IS NULL
    OR JSON_EXTRACT(items, '$[0].actual_kg') <> 8.6
    OR JSON_EXTRACT(items, '$[1].weight_kg') <> 2
    OR JSON_EXTRACT(items, '$[1].actual_kg') IS NULL
    OR JSON_EXTRACT(items, '$[1].actual_kg') <> 2.8
    OR scheduled_at IS NULL
    OR picked_at IS NULL
    OR weighed_at IS NULL
  );

UPDATE pickup_requests
SET items = JSON_SET(items, '$[0].actual_kg', 7.5),
    scheduled_at = COALESCE(
      scheduled_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 2 DAY), '13:00:00')
    ),
    picked_at = COALESCE(
      picked_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 2 DAY), '13:30:00')
    ),
    weighed_at = COALESCE(
      weighed_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 2 DAY), '14:00:00')
    ),
    completed_at = COALESCE(
      completed_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 2 DAY), '14:30:00')
    )
WHERE code = 'DEMO-RSK-DONE-001'
  AND (
    JSON_EXTRACT(items, '$[0].actual_kg') IS NULL
    OR JSON_EXTRACT(items, '$[0].actual_kg') <> 7.5
    OR scheduled_at IS NULL
    OR picked_at IS NULL
    OR weighed_at IS NULL
    OR completed_at IS NULL
  );

UPDATE pickup_requests
SET scheduled_at = COALESCE(
      scheduled_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 DAY), '09:00:00')
    ),
    picked_at = COALESCE(
      picked_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 DAY), '09:30:00')
    ),
    weighed_at = COALESCE(
      weighed_at, TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 DAY), '10:00:00')
    ),
    completed_at = NULL
WHERE code = 'DEMO-RSK-DISPUTE-001'
  AND (
    scheduled_at IS NULL
    OR picked_at IS NULL
    OR weighed_at IS NULL
    OR completed_at IS NOT NULL
  );

UPDATE pickup_requests
SET status = 'dijemput',
    collector_id = @demo_collector_id,
    scheduled_at = COALESCE(scheduled_at, TIMESTAMP(CURDATE(), '09:00:00')),
    picked_at = COALESCE(picked_at, TIMESTAMP(CURDATE(), '10:00:00')),
    items = JSON_SET(items, '$[0].actual_kg', NULL)
WHERE code = 'DEMO-RSK-PICKUP-001'
  AND (
    status <> 'dijemput'
    OR NOT (collector_id <=> @demo_collector_id)
    OR scheduled_at IS NULL
    OR picked_at IS NULL
    OR JSON_CONTAINS_PATH(items, 'one', '$[0].actual_kg') = 0
    OR JSON_TYPE(JSON_EXTRACT(items, '$[0].actual_kg')) <> 'NULL'
  );

UPDATE pickup_requests
SET items = JSON_SET(items, '$[0].actual_kg', NULL, '$[1].actual_kg', NULL)
WHERE code IN ('DEMO-RSK-WAIT-001', 'DEMO-RSK-OPEN-001')
  AND (
    JSON_CONTAINS_PATH(items, 'one', '$[0].actual_kg', '$[1].actual_kg') = 0
    OR JSON_EXTRACT(items, '$[0].actual_kg') IS NULL
    OR JSON_EXTRACT(items, '$[1].actual_kg') IS NULL
    OR JSON_TYPE(JSON_EXTRACT(items, '$[0].actual_kg')) <> 'NULL'
    OR JSON_TYPE(JSON_EXTRACT(items, '$[1].actual_kg')) <> 'NULL'
  );

DELETE transactions
FROM transactions
JOIN pickup_requests ON pickup_requests.id = transactions.request_id
WHERE pickup_requests.code = 'DEMO-RSK-DISPUTE-001';

INSERT IGNORE INTO transactions (
  request_id, status, final_weight, final_total, commission, details
)
SELECT request.id, 'selesai', request.final_weight, request.final_total,
       ROUND(request.final_total * 0.05), JSON_OBJECT('items', request.items)
FROM pickup_requests AS request
WHERE request.code = 'DEMO-RSK-DONE-001'
  AND NOT EXISTS (
    SELECT 1 FROM transactions existing WHERE existing.request_id = request.id
  );

INSERT INTO topups (
  code, collector_id, amount, sender, status, note, proof_image
)
SELECT 'DEMO-TOP-APPROVED-001', @demo_collector_id, 200000,
       'Budi Santoso (Demo)', 'disetujui', 'Top-up contoh disetujui.',
       'demo-transfer-approved.jpg'
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM topups WHERE code = 'DEMO-TOP-APPROVED-001'
);

INSERT INTO topups (
  code, collector_id, amount, sender, status, note, proof_image
)
SELECT 'DEMO-TOP-PENDING-001', @demo_collector_id, 75000,
       'Budi Santoso (Demo)', 'menunggu', 'Top-up contoh menunggu verifikasi.',
       ''
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM topups WHERE code = 'DEMO-TOP-PENDING-001'
);

INSERT INTO disputes (
  code, request_id, complaint, collector_note, resolution, penalty, status
)
SELECT
  'DEMO-SKT-001', request.id,
  'Harga dibayar di lokasi lebih rendah daripada harga yang dikunci.',
  'Barang dianggap sedikit basah saat ditimbang.',
  '', 0, 'menunggu'
FROM pickup_requests AS request
WHERE request.code = 'DEMO-RSK-DISPUTE-001'
  AND NOT EXISTS (
    SELECT 1 FROM disputes WHERE code = 'DEMO-SKT-001'
  );
