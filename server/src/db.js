const mysql = require('mysql2/promise');
require('dotenv').config();

const DB_CONFIG = {
  host: process.env.DB_HOST || '127.0.0.1',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'fleet_go',
};

let pool = null;

async function ensureSchema() {
  const adminConn = await mysql.createConnection({
    host: DB_CONFIG.host,
    port: DB_CONFIG.port,
    user: DB_CONFIG.user,
    password: DB_CONFIG.password,
  });

  await adminConn.query(
    `CREATE DATABASE IF NOT EXISTS \`${DB_CONFIG.database}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci`
  );
  await adminConn.end();

  pool = mysql.createPool({
    ...DB_CONFIG,
    waitForConnections: true,
    connectionLimit: 10,
    timezone: '+07:00',
  });

  await pool.query(`
    CREATE TABLE IF NOT EXISTS vehicles (
      id INT AUTO_INCREMENT PRIMARY KEY,
      plate_number VARCHAR(32) NOT NULL UNIQUE,
      name VARCHAR(120) NOT NULL,
      vehicle_type VARCHAR(80) NOT NULL,
      capacity_tons DOUBLE NOT NULL DEFAULT 1.5,
      fuel_consumption_per_100km DOUBLE NOT NULL DEFAULT 9.0,
      fuel_type VARCHAR(32) NOT NULL DEFAULT 'diesel',
      toll_multiplier DOUBLE NOT NULL DEFAULT 1.0,
      odometer_km DOUBLE NOT NULL DEFAULT 0,
      status VARCHAR(32) NOT NULL DEFAULT 'available',
      phone_device_id VARCHAR(64) NULL
    ) ENGINE=InnoDB
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS drivers (
      id INT AUTO_INCREMENT PRIMARY KEY,
      full_name VARCHAR(120) NOT NULL,
      phone VARCHAR(32) NOT NULL,
      license_number VARCHAR(64) NOT NULL,
      license_class VARCHAR(16) NOT NULL,
      default_vehicle_id INT NULL,
      status VARCHAR(32) NOT NULL DEFAULT 'available'
    ) ENGINE=InnoDB
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS toll_stations (
      id INT AUTO_INCREMENT PRIMARY KEY,
      name VARCHAR(150) NOT NULL,
      route_name VARCHAR(150) NOT NULL,
      latitude DOUBLE NOT NULL,
      longitude DOUBLE NOT NULL,
      base_fee_vnd DOUBLE NOT NULL
    ) ENGINE=InnoDB
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS trips (
      id INT AUTO_INCREMENT PRIMARY KEY,
      code VARCHAR(32) NOT NULL UNIQUE,
      title VARCHAR(200) NOT NULL,
      vehicle_plate VARCHAR(32) NOT NULL,
      driver_name VARCHAR(120) NOT NULL,
      scheduled_at DATETIME NOT NULL,
      started_at DATETIME NULL,
      completed_at DATETIME NULL,
      status VARCHAR(32) NOT NULL DEFAULT 'scheduled',
      waypoints_json LONGTEXT NOT NULL,
      planned_polyline_json LONGTEXT NULL,
      planned_distance_km DOUBLE NOT NULL DEFAULT 0,
      actual_distance_km DOUBLE NOT NULL DEFAULT 0,
      estimated_duration_min DOUBLE NOT NULL DEFAULT 0,
      fuel_price_per_liter DOUBLE NOT NULL DEFAULT 21500,
      estimated_fuel_cost_vnd DOUBLE NOT NULL DEFAULT 0,
      actual_fuel_cost_vnd DOUBLE NOT NULL DEFAULT 0,
      total_toll_fee_vnd DOUBLE NOT NULL DEFAULT 0,
      notes TEXT NULL,
      updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    ) ENGINE=InnoDB
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS trip_tracks (
      id BIGINT AUTO_INCREMENT PRIMARY KEY,
      trip_code VARCHAR(32) NOT NULL,
      vehicle_plate VARCHAR(32) NOT NULL,
      latitude DOUBLE NOT NULL,
      longitude DOUBLE NOT NULL,
      speed_kmh DOUBLE NOT NULL DEFAULT 0,
      recorded_at DATETIME NOT NULL,
      INDEX idx_trip_tracks_code_time (trip_code, recorded_at)
    ) ENGINE=InnoDB
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS trip_toll_logs (
      id BIGINT AUTO_INCREMENT PRIMARY KEY,
      trip_code VARCHAR(32) NOT NULL,
      vehicle_plate VARCHAR(32) NOT NULL,
      toll_station_id INT NULL,
      station_name VARCHAR(150) NOT NULL,
      fee_vnd DOUBLE NOT NULL,
      passed_at DATETIME NOT NULL,
      auto_detected TINYINT(1) NOT NULL DEFAULT 1,
      UNIQUE KEY uq_trip_station (trip_code, station_name)
    ) ENGINE=InnoDB
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS vehicle_live_locations (
      trip_code VARCHAR(32) PRIMARY KEY,
      vehicle_plate VARCHAR(32) NOT NULL,
      driver_name VARCHAR(120) NOT NULL,
      latitude DOUBLE NOT NULL,
      longitude DOUBLE NOT NULL,
      speed_kmh DOUBLE NOT NULL DEFAULT 0,
      actual_distance_km DOUBLE NOT NULL DEFAULT 0,
      actual_fuel_cost_vnd DOUBLE NOT NULL DEFAULT 0,
      total_toll_fee_vnd DOUBLE NOT NULL DEFAULT 0,
      status VARCHAR(32) NOT NULL DEFAULT 'in_progress',
      updated_at DATETIME NOT NULL,
      INDEX idx_vll_plate (vehicle_plate)
    ) ENGINE=InnoDB
  `);

  // Migrate bảng cũ nếu khóa chính đang là vehicle_plate (tránh xe sau ghi đè xe trước)
  const [pkCols] = await pool.query(
    `SHOW KEYS FROM vehicle_live_locations WHERE Key_name = 'PRIMARY'`
  );
  if (pkCols.length === 1 && pkCols[0].Column_name === 'vehicle_plate') {
    await pool.query(
      `ALTER TABLE vehicle_live_locations DROP PRIMARY KEY, ADD PRIMARY KEY (trip_code)`
    );
  }

  return pool;
}

function getPool() {
  if (!pool) {
    throw new Error('MySQL pool has not been initialized yet.');
  }
  return pool;
}

module.exports = { ensureSchema, getPool, DB_CONFIG };
