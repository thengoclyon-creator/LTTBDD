import 'package:latlong2/latlong.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/driver.dart';
import '../models/toll_station.dart';
import '../models/trip.dart';
import '../models/trip_toll_log.dart';
import '../models/trip_track_point.dart';
import '../models/vehicle.dart';
import '../models/waypoint.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String _dbName = 'fleet_delivery.db';
  static const int _dbVersion = 2;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          setting_key TEXT PRIMARY KEY,
          setting_value TEXT NOT NULL
        )
      ''');
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE vehicles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        plate_number TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        vehicle_type TEXT NOT NULL,
        capacity_tons REAL NOT NULL,
        fuel_consumption_per_100km REAL NOT NULL,
        fuel_type TEXT NOT NULL,
        toll_multiplier REAL NOT NULL DEFAULT 1.0,
        odometer_km REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'available',
        phone_device_id TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE drivers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        full_name TEXT NOT NULL,
        phone TEXT NOT NULL,
        license_number TEXT NOT NULL,
        license_class TEXT NOT NULL,
        default_vehicle_id INTEGER,
        status TEXT NOT NULL DEFAULT 'available',
        FOREIGN KEY (default_vehicle_id) REFERENCES vehicles(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE toll_stations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        route_name TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        base_fee_vnd REAL NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE trips (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        vehicle_id INTEGER NOT NULL,
        driver_id INTEGER NOT NULL,
        scheduled_at TEXT NOT NULL,
        started_at TEXT,
        completed_at TEXT,
        status TEXT NOT NULL DEFAULT 'scheduled',
        waypoints_json TEXT NOT NULL,
        planned_polyline_json TEXT,
        planned_distance_km REAL NOT NULL DEFAULT 0,
        actual_distance_km REAL NOT NULL DEFAULT 0,
        estimated_duration_min REAL NOT NULL DEFAULT 0,
        fuel_price_per_liter REAL NOT NULL DEFAULT 21500,
        estimated_fuel_cost_vnd REAL NOT NULL DEFAULT 0,
        actual_fuel_cost_vnd REAL NOT NULL DEFAULT 0,
        total_toll_fee_vnd REAL NOT NULL DEFAULT 0,
        notes TEXT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (driver_id) REFERENCES drivers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE trip_toll_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trip_id INTEGER NOT NULL,
        vehicle_id INTEGER NOT NULL,
        toll_station_id INTEGER NOT NULL,
        station_name TEXT NOT NULL,
        fee_vnd REAL NOT NULL,
        passed_at TEXT NOT NULL,
        auto_detected INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (toll_station_id) REFERENCES toll_stations(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE trip_tracks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trip_id INTEGER NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        speed_kmh REAL NOT NULL DEFAULT 0,
        recorded_at TEXT NOT NULL,
        FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');

    await _seedSampleData(db);
  }

  Future<void> _seedSampleData(Database db) async {
    // 1. Xe mẫu (n xe)
    final v1Id = await db.insert(
      'vehicles',
      const Vehicle(
        plateNumber: '51C-456.78',
        name: 'Hyundai Porter H150',
        vehicleType: 'Xe tải nhẹ 1.5T',
        capacityTons: 1.5,
        fuelConsumptionPer100Km: 8.5,
        fuelType: FuelType.diesel,
        tollMultiplier: 1.0,
        odometerKm: 42350,
        status: VehicleStatus.available,
        phoneDeviceId: 'PHONE-XE-01',
      ).toMap(),
    );

    final v2Id = await db.insert(
      'vehicles',
      const Vehicle(
        plateNumber: '51D-889.12',
        name: 'Isuzu NPR400',
        vehicleType: 'Xe tải trung 3.5T',
        capacityTons: 3.5,
        fuelConsumptionPer100Km: 12.0,
        fuelType: FuelType.diesel,
        tollMultiplier: 1.4,
        odometerKm: 67810,
        status: VehicleStatus.available,
        phoneDeviceId: 'PHONE-XE-02',
      ).toMap(),
    );

    final v3Id = await db.insert(
      'vehicles',
      const Vehicle(
        plateNumber: '51A-902.34',
        name: 'Suzuki Carry Van',
        vehicleType: 'Xe bán tải / Van',
        capacityTons: 0.75,
        fuelConsumptionPer100Km: 7.2,
        fuelType: FuelType.gasoline,
        tollMultiplier: 1.0,
        odometerKm: 28140,
        status: VehicleStatus.available,
        phoneDeviceId: 'PHONE-XE-03',
      ).toMap(),
    );

    // 2. Tài xế mẫu (m tài xế)
    final d1Id = await db.insert(
      'drivers',
      Driver(
        fullName: 'Nguyễn Văn Hùng',
        phone: '0903 112 456',
        licenseNumber: '790198001234',
        licenseClass: 'C',
        defaultVehicleId: v1Id,
        status: DriverStatus.available,
      ).toMap(),
    );

    final d2Id = await db.insert(
      'drivers',
      Driver(
        fullName: 'Trần Minh Tuấn',
        phone: '0918 445 789',
        licenseNumber: '790195005678',
        licenseClass: 'C',
        defaultVehicleId: v2Id,
        status: DriverStatus.available,
      ).toMap(),
    );

    final d3Id = await db.insert(
      'drivers',
      Driver(
        fullName: 'Lê Hoàng Nam',
        phone: '0987 654 321',
        licenseNumber: '790201009988',
        licenseClass: 'B2',
        defaultVehicleId: v3Id,
        status: DriverStatus.available,
      ).toMap(),
    );

    // 3. Trạm thu phí mẫu quanh khu vực TP.HCM - Đông/Tây Nam Bộ
    final t1Id = await db.insert(
      'toll_stations',
      const TollStation(
        name: 'Trạm Xa lộ Hà Nội',
        routeName: 'Xa lộ Hà Nội - Thủ Đức',
        latitude: 10.8315,
        longitude: 106.7641,
        baseFeeVnd: 35000,
      ).toMap(),
    );

    final t2Id = await db.insert(
      'toll_stations',
      const TollStation(
        name: 'Trạm Long Phước (CT HLD)',
        routeName: 'Cao tốc TP.HCM - Long Thành',
        latitude: 10.8087,
        longitude: 106.8355,
        baseFeeVnd: 45000,
      ).toMap(),
    );

    final t3Id = await db.insert(
      'toll_stations',
      const TollStation(
        name: 'Trạm An Sương - An Lạc',
        routeName: 'Quốc lộ 1A',
        latitude: 10.8421,
        longitude: 106.6129,
        baseFeeVnd: 25000,
      ).toMap(),
    );

    final t4Id = await db.insert(
      'toll_stations',
      const TollStation(
        name: 'Trạm Chợ Đệm (CT Trung Lương)',
        routeName: 'Cao tốc TP.HCM - Trung Lương',
        latitude: 10.6889,
        longitude: 106.5661,
        baseFeeVnd: 40000,
      ).toMap(),
    );

    final t5Id = await db.insert(
      'toll_stations',
      const TollStation(
        name: 'Trạm Phú Mỹ (Cầu Phú Mỹ)',
        routeName: 'Vành đai 2 - Cát Lái',
        latitude: 10.7453,
        longitude: 106.7449,
        baseFeeVnd: 30000,
      ).toMap(),
    );

    final now = DateTime.now();

    // 4. Chuyến đi mẫu đã hoàn thành để hiển thị thống kê xăng & lộ phí ngay
    const trip1Polyline = [
      LatLng(10.7769, 106.7009),
      LatLng(10.8087, 106.8355),
      LatLng(10.7905, 106.9532),
      LatLng(10.9574, 106.8427),
    ];
    final trip1Id = await db.insert(
      'trips',
      Trip(
        code: 'CH-1001',
        title: 'Giao hàng tuyến Long Thành - Biên Hòa',
        vehicleId: v1Id,
        driverId: d1Id,
        scheduledAt: now.subtract(const Duration(days: 2, hours: 3)),
        startedAt: now.subtract(const Duration(days: 2, hours: 3)),
        completedAt: now.subtract(const Duration(days: 2, hours: 1)),
        status: TripStatus.completed,
        waypoints: const [
          Waypoint(
            name: 'Kho Trung Tâm Q.1, TP.HCM',
            latitude: 10.7769,
            longitude: 106.7009,
            isCompleted: true,
          ),
          Waypoint(
            name: 'KCN Long Thành, Đồng Nai',
            latitude: 10.7905,
            longitude: 106.9532,
            isCompleted: true,
          ),
          Waypoint(
            name: 'TP. Biên Hòa, Đồng Nai',
            latitude: 10.9574,
            longitude: 106.8427,
            isCompleted: true,
          ),
        ],
        plannedPolyline: trip1Polyline,
        plannedDistanceKm: 64.5,
        actualDistanceKm: 66.2,
        estimatedDurationMin: 95,
        fuelPricePerLiter: 19200,
        estimatedFuelCostVnd: 105264,
        actualFuelCostVnd: 108038,
        totalTollFeeVnd: 80000,
        notes: 'Giao linh kiện điện tử đúng hẹn',
      ).toMap(),
    );

    await db.insert(
      'trip_toll_logs',
      TripTollLog(
        tripId: trip1Id,
        vehicleId: v1Id,
        tollStationId: t2Id,
        stationName: 'Trạm Long Phước (CT HLD)',
        feeVnd: 45000,
        passedAt: now.subtract(const Duration(days: 2, hours: 2, minutes: 30)),
      ).toMap(),
    );
    await db.insert(
      'trip_toll_logs',
      TripTollLog(
        tripId: trip1Id,
        vehicleId: v1Id,
        tollStationId: t1Id,
        stationName: 'Trạm Xa lộ Hà Nội',
        feeVnd: 35000,
        passedAt: now.subtract(const Duration(days: 2, hours: 1, minutes: 20)),
      ).toMap(),
    );

    for (var i = 0; i < trip1Polyline.length; i++) {
      await db.insert(
        'trip_tracks',
        TripTrackPoint(
          tripId: trip1Id,
          latitude: trip1Polyline[i].latitude,
          longitude: trip1Polyline[i].longitude,
          speedKmh: 48,
          recordedAt: now
              .subtract(const Duration(days: 2, hours: 3))
              .add(Duration(minutes: i * 35)),
        ).toMap(),
      );
    }

    const trip2Polyline = [
      LatLng(10.7769, 106.7009),
      LatLng(10.6889, 106.5661),
      LatLng(10.5359, 106.4137),
      LatLng(10.3600, 106.3600),
    ];
    final trip2Id = await db.insert(
      'trips',
      Trip(
        code: 'CH-1002',
        title: 'Giao hàng tuyến Long An - Mỹ Tho',
        vehicleId: v2Id,
        driverId: d2Id,
        scheduledAt: now.subtract(const Duration(days: 1, hours: 5)),
        startedAt: now.subtract(const Duration(days: 1, hours: 5)),
        completedAt: now.subtract(const Duration(days: 1, hours: 2)),
        status: TripStatus.completed,
        waypoints: const [
          Waypoint(
            name: 'Kho Trung Tâm Q.1, TP.HCM',
            latitude: 10.7769,
            longitude: 106.7009,
            isCompleted: true,
          ),
          Waypoint(
            name: 'TP. Tân An, Long An',
            latitude: 10.5359,
            longitude: 106.4137,
            isCompleted: true,
          ),
          Waypoint(
            name: 'TP. Mỹ Tho, Tiền Giang',
            latitude: 10.3600,
            longitude: 106.3600,
            isCompleted: true,
          ),
        ],
        plannedPolyline: trip2Polyline,
        plannedDistanceKm: 76.0,
        actualDistanceKm: 78.4,
        estimatedDurationMin: 115,
        fuelPricePerLiter: 19200,
        estimatedFuelCostVnd: 175104,
        actualFuelCostVnd: 180634,
        totalTollFeeVnd: 56000,
        notes: 'Xe tải 3.5T giao hàng nông sản',
      ).toMap(),
    );

    await db.insert(
      'trip_toll_logs',
      TripTollLog(
        tripId: trip2Id,
        vehicleId: v2Id,
        tollStationId: t4Id,
        stationName: 'Trạm Chợ Đệm (CT Trung Lương)',
        feeVnd: 56000,
        passedAt: now.subtract(const Duration(days: 1, hours: 4)),
      ).toMap(),
    );

    // Chuyến đi đã lên lịch cho hôm nay
    await db.insert(
      'trips',
      Trip(
        code: 'CH-1003',
        title: 'Giao hàng KCN Tân Bình - Sóng Thần - Cát Lái',
        vehicleId: v3Id,
        driverId: d3Id,
        scheduledAt: now.add(const Duration(hours: 1)),
        status: TripStatus.scheduled,
        waypoints: const [
          Waypoint(
            name: 'Kho Trung Tâm Q.1, TP.HCM',
            latitude: 10.7769,
            longitude: 106.7009,
          ),
          Waypoint(
            name: 'KCN Tân Bình, TP.HCM',
            latitude: 10.8172,
            longitude: 106.6345,
          ),
          Waypoint(
            name: 'KCN Sóng Thần, Bình Dương',
            latitude: 10.8878,
            longitude: 106.7524,
          ),
          Waypoint(
            name: 'Cảng Cát Lái, TP. Thủ Đức',
            latitude: 10.7586,
            longitude: 106.7931,
          ),
        ],
        plannedPolyline: const [
          LatLng(10.7769, 106.7009),
          LatLng(10.8172, 106.6345),
          LatLng(10.8878, 106.7524),
          LatLng(10.7586, 106.7931),
        ],
        plannedDistanceKm: 42.8,
        estimatedDurationMin: 78,
        fuelPricePerLiter: 21500,
        estimatedFuelCostVnd: 66254,
        totalTollFeeVnd: 30000,
        notes: 'Bấm Bắt đầu chuyến để chạy GPS hoặc mô phỏng di chuyển',
      ).toMap(),
    );

    // Log trạm Cầu Phú Mỹ mẫu cho v3Id trong chuyến trước đó không dùng ở đây
    assert(t3Id > 0 && t5Id > 0);
  }

  // ==================== VEHICLES ====================
  Future<List<Vehicle>> getVehicles() async {
    final db = await database;
    final maps = await db.query('vehicles', orderBy: 'id DESC');
    return maps.map(Vehicle.fromMap).toList();
  }

  Future<int> insertVehicle(Vehicle vehicle) async {
    final db = await database;
    return db.insert('vehicles', vehicle.toMap());
  }

  Future<int> updateVehicle(Vehicle vehicle) async {
    final db = await database;
    return db.update(
      'vehicles',
      vehicle.toMap(),
      where: 'id = ?',
      whereArgs: [vehicle.id],
    );
  }

  Future<int> deleteVehicle(int id) async {
    final db = await database;
    return db.delete('vehicles', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== DRIVERS ====================
  Future<List<Driver>> getDrivers() async {
    final db = await database;
    final maps = await db.query('drivers', orderBy: 'id DESC');
    return maps.map(Driver.fromMap).toList();
  }

  Future<int> insertDriver(Driver driver) async {
    final db = await database;
    return db.insert('drivers', driver.toMap());
  }

  Future<int> updateDriver(Driver driver) async {
    final db = await database;
    return db.update(
      'drivers',
      driver.toMap(),
      where: 'id = ?',
      whereArgs: [driver.id],
    );
  }

  Future<int> deleteDriver(int id) async {
    final db = await database;
    return db.delete('drivers', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== TOLL STATIONS ====================
  Future<List<TollStation>> getTollStations() async {
    final db = await database;
    final maps = await db.query('toll_stations', orderBy: 'name ASC');
    return maps.map(TollStation.fromMap).toList();
  }

  Future<int> insertTollStation(TollStation station) async {
    final db = await database;
    return db.insert('toll_stations', station.toMap());
  }

  Future<int> updateTollStation(TollStation station) async {
    final db = await database;
    return db.update(
      'toll_stations',
      station.toMap(),
      where: 'id = ?',
      whereArgs: [station.id],
    );
  }

  Future<int> deleteTollStation(int id) async {
    final db = await database;
    return db.delete('toll_stations', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== TRIPS ====================
  Future<List<Trip>> getTrips() async {
    final db = await database;
    final maps = await db.query('trips', orderBy: 'scheduled_at DESC');
    return maps.map(Trip.fromMap).toList();
  }

  Future<int> insertTrip(Trip trip) async {
    final db = await database;
    return db.insert('trips', trip.toMap());
  }

  Future<int> updateTrip(Trip trip) async {
    final db = await database;
    return db.update(
      'trips',
      trip.toMap(),
      where: 'id = ?',
      whereArgs: [trip.id],
    );
  }

  Future<int> deleteTrip(int id) async {
    final db = await database;
    return db.delete('trips', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== TOLL LOGS ====================
  Future<List<TripTollLog>> getTollLogs({int? tripId}) async {
    final db = await database;
    final maps = await db.query(
      'trip_toll_logs',
      where: tripId != null ? 'trip_id = ?' : null,
      whereArgs: tripId != null ? [tripId] : null,
      orderBy: 'passed_at DESC',
    );
    return maps.map(TripTollLog.fromMap).toList();
  }

  Future<int> insertTollLog(TripTollLog log) async {
    final db = await database;
    return db.insert('trip_toll_logs', log.toMap());
  }

  // ==================== TRACK POINTS (LƯU VẾT GPS) ====================
  Future<List<TripTrackPoint>> getTrackPoints(int tripId) async {
    final db = await database;
    final maps = await db.query(
      'trip_tracks',
      where: 'trip_id = ?',
      whereArgs: [tripId],
      orderBy: 'recorded_at ASC',
    );
    return maps.map(TripTrackPoint.fromMap).toList();
  }

  Future<int> insertTrackPoint(TripTrackPoint point) async {
    final db = await database;
    return db.insert('trip_tracks', point.toMap());
  }

  Future<int> deleteTrackPointsByIds(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return db.delete(
      'trip_tracks',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> clearTrackPoints(int tripId) async {
    final db = await database;
    return db.delete(
      'trip_tracks',
      where: 'trip_id = ?',
      whereArgs: [tripId],
    );
  }

  // ==================== APP SETTINGS ====================
  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'setting_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['setting_value'] as String?;
  }

  Future<void> saveSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_settings',
      {'setting_key': key, 'setting_value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
