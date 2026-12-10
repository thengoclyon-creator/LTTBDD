const express = require('express');
const cors = require('cors');
const os = require('os');
const path = require('path');
require('dotenv').config();

const { ensureSchema, getPool, DB_CONFIG } = require('./db');

const app = express();
const PORT = Number(process.env.PORT || 3000);

app.use(cors());
app.use(express.json({ limit: '5mb' }));
app.use(express.static(path.join(__dirname, '..', 'public')));

function haversineKm(lat1, lng1, lat2, lng2) {
  const toRad = (d) => (d * Math.PI) / 180;
  const R = 6371;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function isEmulatorDefaultGps(lat, lng) {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return true;
  return haversineKm(lat, lng, 37.4219983, -122.084) <= 15;
}

function toMysqlDateTime(isoString) {
  const dt = isoString ? new Date(isoString) : new Date();
  if (Number.isNaN(dt.getTime())) return new Date().toISOString().slice(0, 19).replace('T', ' ');
  const pad = (n) => String(n).padStart(2, '0');
  return `${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())} ${pad(
    dt.getHours()
  )}:${pad(dt.getMinutes())}:${pad(dt.getSeconds())}`;
}

function getLanIps() {
  const nets = os.networkInterfaces();
  const ips = [];
  for (const iface of Object.values(nets)) {
    for (const info of iface || []) {
      if (info.family === 'IPv4' && !info.internal) {
        ips.push(info.address);
      }
    }
  }
  return ips;
}

app.get('/api/health', async (_req, res) => {
  try {
    const pool = getPool();
    await pool.query('SELECT 1');
    res.json({
      ok: true,
      mysql: 'connected',
      database: DB_CONFIG.database,
      lanIps: getLanIps(),
      port: PORT,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Điện thoại tài xế đẩy tọa độ GPS mới lên MySQL (gọi từ FleetProvider._recordPointForTrip)
app.post('/api/tracking/point', async (req, res) => {
  try {
    const {
      tripCode,
      title = '',
      vehiclePlate,
      driverName = '',
      latitude,
      longitude,
      speedKmh = 0,
      recordedAt,
      actualDistanceKm = 0,
      actualFuelCostVnd = 0,
      totalTollFeeVnd = 0,
      status = 'in_progress',
      waypointsJson,
      plannedPolylineJson,
    } = req.body;

    if (!tripCode || !vehiclePlate || latitude == null || longitude == null) {
      return res.status(400).json({
        ok: false,
        error: 'Thiếu tripCode, vehiclePlate, latitude hoặc longitude',
      });
    }

    const latNum = Number(latitude);
    const lngNum = Number(longitude);
    if (isEmulatorDefaultGps(latNum, lngNum)) {
      return res.status(400).json({
        ok: false,
        error: 'Từ chối lưu tọa độ mặc định của máy ảo ở Mỹ (37.42, -122.08). Hãy đặt lại Location máy ảo về Việt Nam.',
      });
    }

    const pool = getPool();
    const mysqlTime = toMysqlDateTime(recordedAt);

    // Không để gói GPS trễ ghi đè chuyến đã Hoàn thành / Đã hủy về lại in_progress
    const [existingTrips] = await pool.query(
      `SELECT status FROM trips WHERE code = ? LIMIT 1`,
      [tripCode]
    );
    const currentDbStatus =
      existingTrips.length > 0 ? existingTrips[0].status : null;
    const effectiveStatus =
      currentDbStatus === 'completed' || currentDbStatus === 'cancelled'
        ? currentDbStatus
        : status;
    const effectiveSpeed =
      effectiveStatus === 'completed' || effectiveStatus === 'cancelled'
        ? 0
        : Number(speedKmh);

    await pool.query(
      `INSERT INTO trip_tracks (trip_code, vehicle_plate, latitude, longitude, speed_kmh, recorded_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [tripCode, vehiclePlate, latNum, lngNum, effectiveSpeed, mysqlTime]
    );

    await pool.query(
      `INSERT INTO vehicle_live_locations
        (trip_code, vehicle_plate, driver_name, latitude, longitude, speed_kmh,
         actual_distance_km, actual_fuel_cost_vnd, total_toll_fee_vnd, status, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
        vehicle_plate = VALUES(vehicle_plate),
        driver_name = VALUES(driver_name),
        latitude = VALUES(latitude),
        longitude = VALUES(longitude),
        speed_kmh = VALUES(speed_kmh),
        actual_distance_km = VALUES(actual_distance_km),
        actual_fuel_cost_vnd = VALUES(actual_fuel_cost_vnd),
        total_toll_fee_vnd = VALUES(total_toll_fee_vnd),
        status = VALUES(status),
        updated_at = VALUES(updated_at)`,
      [
        tripCode,
        vehiclePlate,
        driverName,
        latNum,
        lngNum,
        effectiveSpeed,
        Number(actualDistanceKm),
        Number(actualFuelCostVnd),
        Number(totalTollFeeVnd),
        effectiveStatus,
        mysqlTime,
      ]
    );

    if (waypointsJson) {
      await pool.query(
        `INSERT INTO trips
          (code, title, vehicle_plate, driver_name, scheduled_at, status, waypoints_json,
           planned_polyline_json, actual_distance_km, actual_fuel_cost_vnd, total_toll_fee_vnd)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE
          status = VALUES(status),
          waypoints_json = VALUES(waypoints_json),
          planned_polyline_json = COALESCE(VALUES(planned_polyline_json), planned_polyline_json),
          actual_distance_km = VALUES(actual_distance_km),
          actual_fuel_cost_vnd = VALUES(actual_fuel_cost_vnd),
          total_toll_fee_vnd = VALUES(total_toll_fee_vnd)`,
        [
          tripCode,
          title || tripCode,
          vehiclePlate,
          driverName,
          mysqlTime,
          effectiveStatus,
          waypointsJson,
          plannedPolylineJson || null,
          Number(actualDistanceKm),
          Number(actualFuelCostVnd),
          Number(totalTollFeeVnd),
        ]
      );
    } else {
      await pool.query(
        `UPDATE trips
         SET actual_distance_km = ?, actual_fuel_cost_vnd = ?, total_toll_fee_vnd = ?, status = ?
         WHERE code = ?`,
        [
          Number(actualDistanceKm),
          Number(actualFuelCostVnd),
          Number(totalTollFeeVnd),
          effectiveStatus,
          tripCode,
        ]
      );
    }

    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Đồng bộ sự kiện qua trạm BOT
app.post('/api/tracking/toll-log', async (req, res) => {
  try {
    const {
      tripCode,
      vehiclePlate,
      tollStationId = null,
      stationName,
      feeVnd,
      passedAt,
      autoDetected = true,
    } = req.body;

    if (!tripCode || !vehiclePlate || !stationName) {
      return res.status(400).json({ ok: false, error: 'Thiếu thông tin trạm BOT' });
    }

    const pool = getPool();
    await pool.query(
      `INSERT INTO trip_toll_logs
        (trip_code, vehicle_plate, toll_station_id, station_name, fee_vnd, passed_at, auto_detected)
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
        fee_vnd = VALUES(fee_vnd),
        passed_at = VALUES(passed_at)`,
      [
        tripCode,
        vehiclePlate,
        tollStationId,
        stationName,
        Number(feeVnd || 0),
        toMysqlDateTime(passedAt),
        autoDetected ? 1 : 0,
      ]
    );

    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Đồng bộ tạo/cập nhật chuyến đi & danh mục trạm BOT
app.post('/api/trips/sync', async (req, res) => {
  try {
    const {
      code,
      title,
      vehiclePlate,
      driverName,
      scheduledAt,
      startedAt,
      completedAt,
      status = 'scheduled',
      waypointsJson = '[]',
      plannedPolylineJson = null,
      plannedDistanceKm = 0,
      actualDistanceKm = 0,
      estimatedDurationMin = 0,
      fuelPricePerLiter = 21500,
      estimatedFuelCostVnd = 0,
      actualFuelCostVnd = 0,
      totalTollFeeVnd = 0,
      notes = null,
    } = req.body;

    if (!code || !title || !vehiclePlate) {
      return res.status(400).json({ ok: false, error: 'Thiếu code, title hoặc vehiclePlate' });
    }

    const pool = getPool();
    await pool.query(
      `INSERT INTO trips
        (code, title, vehicle_plate, driver_name, scheduled_at, started_at, completed_at,
         status, waypoints_json, planned_polyline_json, planned_distance_km, actual_distance_km,
         estimated_duration_min, fuel_price_per_liter, estimated_fuel_cost_vnd,
         actual_fuel_cost_vnd, total_toll_fee_vnd, notes)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
        title = VALUES(title),
        vehicle_plate = VALUES(vehicle_plate),
        driver_name = VALUES(driver_name),
        scheduled_at = VALUES(scheduled_at),
        started_at = VALUES(started_at),
        completed_at = VALUES(completed_at),
        status = VALUES(status),
        waypoints_json = VALUES(waypoints_json),
        planned_polyline_json = VALUES(planned_polyline_json),
        planned_distance_km = VALUES(planned_distance_km),
        actual_distance_km = VALUES(actual_distance_km),
        estimated_duration_min = VALUES(estimated_duration_min),
        fuel_price_per_liter = VALUES(fuel_price_per_liter),
        estimated_fuel_cost_vnd = VALUES(estimated_fuel_cost_vnd),
        actual_fuel_cost_vnd = VALUES(actual_fuel_cost_vnd),
        total_toll_fee_vnd = VALUES(total_toll_fee_vnd),
        notes = VALUES(notes)`,
      [
        code,
        title,
        vehiclePlate,
        driverName || '',
        toMysqlDateTime(scheduledAt),
        startedAt ? toMysqlDateTime(startedAt) : null,
        completedAt ? toMysqlDateTime(completedAt) : null,
        status,
        waypointsJson,
        plannedPolylineJson,
        Number(plannedDistanceKm),
        Number(actualDistanceKm),
        Number(estimatedDurationMin),
        Number(fuelPricePerLiter),
        Number(estimatedFuelCostVnd),
        Number(actualFuelCostVnd),
        Number(totalTollFeeVnd),
        notes,
      ]
    );

    if (status === 'completed' || status === 'cancelled') {
      await pool.query(
        `UPDATE vehicle_live_locations
         SET status = ?, speed_kmh = 0,
             actual_distance_km = ?, actual_fuel_cost_vnd = ?, total_toll_fee_vnd = ?,
             updated_at = NOW()
         WHERE trip_code = ?`,
        [
          status,
          Number(actualDistanceKm),
          Number(actualFuelCostVnd),
          Number(totalTollFeeVnd),
          code,
        ]
      );
    }

    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Dừng theo dõi / tạm ngưng chuyến trên màn hình giám sát
app.post('/api/tracking/stop', async (req, res) => {
  try {
    const { tripCode, vehiclePlate } = req.body || {};
    if (!tripCode && !vehiclePlate) {
      return res.status(400).json({ ok: false, error: 'Thiếu tripCode hoặc vehiclePlate' });
    }
    const pool = getPool();
    if (tripCode) {
      await pool.query(
        `UPDATE vehicle_live_locations
         SET status = CASE WHEN status IN ('completed', 'cancelled') THEN status ELSE 'paused' END,
             speed_kmh = 0,
             updated_at = NOW()
         WHERE trip_code = ?`,
        [tripCode]
      );
    } else {
      await pool.query(
        `UPDATE vehicle_live_locations
         SET status = CASE WHEN status IN ('completed', 'cancelled') THEN status ELSE 'paused' END,
             speed_kmh = 0,
             updated_at = NOW()
         WHERE vehicle_plate = ?`,
        [vehiclePlate]
      );
    }
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Xóa chuyến khỏi MySQL khi người dùng xóa trên app
app.delete('/api/trips/:code', async (req, res) => {
  try {
    const code = req.params.code;
    const pool = getPool();
    await pool.query(`DELETE FROM vehicle_live_locations WHERE trip_code = ?`, [code]);
    await pool.query(`DELETE FROM trip_tracks WHERE trip_code = ?`, [code]);
    await pool.query(`DELETE FROM trip_toll_logs WHERE trip_code = ?`, [code]);
    await pool.query(`DELETE FROM trips WHERE code = ?`, [code]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Dọn các xe đã hoàn thành/hủy/tạm dừng trên bảng realtime
app.post('/api/live-positions/clear-stale', async (_req, res) => {
  try {
    const pool = getPool();
    await pool.query(
      `DELETE FROM vehicle_live_locations
       WHERE status IN ('completed', 'cancelled', 'paused')
          OR TIMESTAMPDIFF(SECOND, updated_at, NOW()) > 120`
    );
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Đồng bộ danh mục trạm BOT lên MySQL để Web Map hiển thị
app.post('/api/toll-stations/sync', async (req, res) => {
  try {
    const stations = Array.isArray(req.body.stations) ? req.body.stations : [];
    const pool = getPool();
    for (const s of stations) {
      await pool.query(
        `INSERT INTO toll_stations (id, name, route_name, latitude, longitude, base_fee_vnd)
         VALUES (?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE
          name = VALUES(name),
          route_name = VALUES(route_name),
          latitude = VALUES(latitude),
          longitude = VALUES(longitude),
          base_fee_vnd = VALUES(base_fee_vnd)`,
        [s.id || null, s.name, s.routeName || '', Number(s.latitude), Number(s.longitude), Number(s.baseFeeVnd)]
      );
    }
    res.json({ ok: true, count: stations.length });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Endpoint realtime cho Web Map trên Laptop & Điện thoại quản lý
app.get('/api/live-positions', async (_req, res) => {
  try {
    const pool = getPool();
    const [liveVehicles] = await pool.query(
      `SELECT lv.vehicle_plate, lv.trip_code, lv.driver_name, lv.latitude, lv.longitude,
              CASE
                WHEN COALESCE(t.status, lv.status) IN ('completed', 'cancelled', 'paused')
                  OR lv.status = 'paused'
                  OR TIMESTAMPDIFF(SECOND, lv.updated_at, NOW()) > 120
                THEN 0
                ELSE lv.speed_kmh
              END AS speed_kmh,
              GREATEST(lv.actual_distance_km, COALESCE(t.actual_distance_km, 0)) AS actual_distance_km,
              GREATEST(lv.actual_fuel_cost_vnd, COALESCE(t.actual_fuel_cost_vnd, 0)) AS actual_fuel_cost_vnd,
              GREATEST(lv.total_toll_fee_vnd, COALESCE(t.total_toll_fee_vnd, 0)) AS total_toll_fee_vnd,
              CASE
                WHEN COALESCE(t.status, lv.status) IN ('completed', 'cancelled') THEN COALESCE(t.status, lv.status)
                WHEN lv.status = 'paused' OR TIMESTAMPDIFF(SECOND, lv.updated_at, NOW()) > 120 THEN 'paused'
                ELSE COALESCE(t.status, lv.status)
              END AS status,
              lv.updated_at
       FROM vehicle_live_locations lv
       LEFT JOIN trips t ON t.code = lv.trip_code
       ORDER BY lv.updated_at DESC`
    );
    const [trips] = await pool.query(
      `SELECT code, title, vehicle_plate, driver_name, status, planned_polyline_json,
              waypoints_json, planned_distance_km, actual_distance_km, actual_fuel_cost_vnd, total_toll_fee_vnd
       FROM trips ORDER BY updated_at DESC LIMIT 20`
    );
    const [tollStations] = await pool.query(`SELECT * FROM toll_stations`);
    const [tollLogs] = await pool.query(
      `SELECT * FROM trip_toll_logs ORDER BY passed_at DESC LIMIT 30`
    );

    // Lấy vết GPS của các chuyến đang có trong liveVehicles
    const tracksByTrip = {};
    for (const lv of liveVehicles) {
      const [rows] = await pool.query(
        `SELECT latitude, longitude, speed_kmh, recorded_at
         FROM trip_tracks WHERE trip_code = ? ORDER BY recorded_at ASC`,
        [lv.trip_code]
      );
      tracksByTrip[lv.trip_code] = rows;
    }

    res.json({
      ok: true,
      serverTime: new Date().toISOString(),
      lanIps: getLanIps(),
      port: PORT,
      liveVehicles,
      tracksByTrip,
      trips,
      tollStations,
      tollLogs,
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

app.get('/api/trips/:code/tracks', async (req, res) => {
  try {
    const pool = getPool();
    const [rows] = await pool.query(
      `SELECT latitude, longitude, speed_kmh, recorded_at
       FROM trip_tracks WHERE trip_code = ? ORDER BY recorded_at ASC`,
      [req.params.code]
    );
    res.json({ ok: true, tracks: rows });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

async function cleanInvalidEmulatorCoordinates() {
  const pool = getPool();
  await pool.query(
    `DELETE FROM trip_tracks WHERE ABS(latitude - 37.4219983) < 0.2 AND ABS(longitude + 122.084) < 0.2`
  );
  await pool.query(
    `DELETE FROM vehicle_live_locations WHERE ABS(latitude - 37.4219983) < 0.2 AND ABS(longitude + 122.084) < 0.2`
  );
}

async function bootstrap() {
  try {
    await ensureSchema();
    await cleanInvalidEmulatorCoordinates();
    app.listen(PORT, '0.0.0.0', () => {
      const ips = getLanIps();
      console.log(`==================================================`);
      console.log(`FleetGo MySQL Backend & Web Map Monitor running!`);
      console.log(`- Web Map trên Laptop: http://localhost:${PORT}`);
      for (const ip of ips) {
        console.log(`- Điện thoại cùng Wi-Fi: http://${ip}:${PORT}`);
      }
      console.log(`- MySQL Database: ${DB_CONFIG.host}:${DB_CONFIG.port}/${DB_CONFIG.database}`);
      console.log(`==================================================`);
    });
  } catch (err) {
    console.error('Không thể kết nối MySQL:', err.message);
    console.error('Hãy kiểm tra lại file server/.env (DB_USER, DB_PASSWORD, DB_PORT).');
    process.exit(1);
  }
}

bootstrap();
