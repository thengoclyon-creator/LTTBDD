import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/app_constants.dart';
import '../database/database_helper.dart';
import '../models/driver.dart';
import '../models/toll_station.dart';
import '../models/trip.dart';
import '../models/trip_toll_log.dart';
import '../models/trip_track_point.dart';
import '../models/vehicle.dart';
import '../models/waypoint.dart';
import '../services/cost_calculator_service.dart';
import '../services/location_service.dart';
import '../services/routing_service.dart';
import '../services/sync_service.dart';

class VehicleCostStat {
  final Vehicle vehicle;
  final int tripCount;
  final double totalDistanceKm;
  final double totalTollFeeVnd;
  final int tollPassCount;
  final double totalFuelCostVnd;
  final double totalFuelLiters;

  const VehicleCostStat({
    required this.vehicle,
    required this.tripCount,
    required this.totalDistanceKm,
    required this.totalTollFeeVnd,
    required this.tollPassCount,
    required this.totalFuelCostVnd,
    required this.totalFuelLiters,
  });

  double get totalCostVnd => totalTollFeeVnd + totalFuelCostVnd;
}

class FleetProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final LocationService locationService = LocationService();
  final RoutingService routingService = RoutingService();
  final SyncService syncService = SyncService(
    baseUrl: AppConstants.defaultApiBaseUrl,
  );

  List<Vehicle> _vehicles = [];
  List<Driver> _drivers = [];
  List<TollStation> _tollStations = [];
  List<Trip> _trips = [];
  List<TripTollLog> _tollLogs = [];
  List<RemoteLiveVehicle> _remoteLiveVehicles = [];
  Map<String, List<LatLng>> _remoteTracksByTrip = {};

  bool _isLoading = false;
  bool _isServerConnected = false;
  String _serverUrl = AppConstants.defaultApiBaseUrl;
  LatLng? _currentDevicePosition;
  String? _locationError;

  // Tracking state cho các chuyến đang chạy (hỗ trợ mô phỏng nhiều xe cùng lúc)
  int? _focusedTrackingTripId;
  int? _gpsTrackingTripId;
  final Map<int, List<TripTrackPoint>> _trackPointsByTrip = {};
  final Map<int, List<LatLng>> _snappedByTrip = {};
  final Map<int, int> _snappedSourceCounts = {};
  final Set<int> _snappingTripIds = {};
  StreamSubscription<Position>? _gpsSub;
  final Map<int, Timer> _simTimers = {};
  final Map<int, int> _simIndices = {};
  Timer? _remotePollTimer;

  List<Vehicle> get vehicles => _vehicles;
  List<Driver> get drivers => _drivers;
  List<TollStation> get tollStations => _tollStations;
  List<Trip> get trips => _trips;
  List<TripTollLog> get tollLogs => _tollLogs;
  List<RemoteLiveVehicle> get remoteLiveVehicles => _remoteLiveVehicles;
  Map<String, List<LatLng>> get remoteTracksByTrip => _remoteTracksByTrip;

  bool get isLoading => _isLoading;
  bool get isServerConnected => _isServerConnected;
  String get serverUrl => _serverUrl;
  LatLng? get currentDevicePosition => _currentDevicePosition;
  String? get locationError => _locationError;

  int? get trackingTripId =>
      _focusedTrackingTripId ??
      _gpsTrackingTripId ??
      (_simTimers.isNotEmpty ? _simTimers.keys.last : null);
  bool get isTracking => _gpsTrackingTripId != null || _simTimers.isNotEmpty;
  bool get isSimulating =>
      trackingTripId != null && _simTimers.containsKey(trackingTripId);
  List<TripTrackPoint> get activeTrackPoints =>
      trackPointsForActiveTrip(trackingTripId);
  List<LatLng> get activeDisplayPolyline =>
      displayPolylineForTrip(trackingTripId);

  bool isTripTracked(int? tripId) =>
      tripId != null &&
      (_gpsTrackingTripId == tripId || _simTimers.containsKey(tripId));

  bool isTripSimulating(int? tripId) =>
      tripId != null && _simTimers.containsKey(tripId);

  List<TripTrackPoint> trackPointsForActiveTrip(int? tripId) {
    if (tripId == null) return const [];
    return _trackPointsByTrip[tripId] ?? const [];
  }

  List<LatLng> displayPolylineForTrip(int? tripId) {
    if (tripId == null) return const [];
    final points = _trackPointsByTrip[tripId] ?? const <TripTrackPoint>[];
    final snapped = _snappedByTrip[tripId];
    if (snapped != null && snapped.length >= 2) {
      final snappedSourceCount = _snappedSourceCounts[tripId] ?? 0;
      if (!isTripSimulating(tripId) && points.length > snappedSourceCount) {
        return [
          ...snapped,
          ...points.skip(snappedSourceCount).map((e) => e.latLng),
        ];
      }
      return snapped;
    }
    return points.map((e) => e.latLng).toList();
  }

  /// Keeps the focused vehicle aligned with the visible end of its GPS trail.
  LatLng? get activeDisplayHead {
    final display = activeDisplayPolyline;
    if (display.isNotEmpty) return display.last;
    final points = activeTrackPoints;
    if (points.isNotEmpty) return points.last.latLng;
    return null;
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();
    final savedUrl = await _db.getSetting('server_url');
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      _serverUrl = savedUrl.trim();
      syncService.baseUrl = _serverUrl;
    }
    await reloadAll();
    _isLoading = false;
    notifyListeners();
    unawaited(_hydrateAndSyncOnStartup());
    startRemoteLivePolling();
  }

  Future<void> _hydrateAndSyncOnStartup() async {
    for (final trip in List<Trip>.from(_trips)) {
      if (trip.status != TripStatus.cancelled) {
        await ensureRealRoadPolyline(trip);
      }
    }
    await _syncInitialCatalogToMySql();
  }

  /// Đảm bảo chuyến đi có đường polyline bám theo đường phố thật từ OSRM
  /// (thay thế đường nối thẳng giữa các waypoint trong dữ liệu mẫu hoặc lúc mất mạng).
  Future<Trip> ensureRealRoadPolyline(Trip trip) async {
    if (trip.waypoints.length < 2) return trip;
    final looksLikeStraightLine =
        trip.plannedPolyline.length <= trip.waypoints.length + 2;
    if (!looksLikeStraightLine) return trip;

    final route = await routingService.calculateOrderedRoute(trip.waypoints);
    if (!route.usedOnlineOsrm ||
        route.polyline.length <= trip.waypoints.length) {
      return trip;
    }

    final vehicle = getVehicleById(trip.vehicleId);
    final fuelVnd = CostCalculatorService.calculateFuelCost(
      distanceKm: route.distanceKm,
      consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
      fuelPricePerLiter: trip.fuelPricePerLiter,
    ).fuelCostVnd;

    final updated = trip.copyWith(
      plannedPolyline: route.polyline,
      plannedDistanceKm: route.distanceKm,
      estimatedDurationMin: route.durationMinutes,
      estimatedFuelCostVnd: fuelVnd,
    );
    await _db.updateTrip(updated);
    final idx = _trips.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      _trips[idx] = updated;
      notifyListeners();
    }
    return updated;
  }

  bool isEmulatorDefaultCoordinate(LatLng pos) {
    return locationService.distanceMeters(
          pos,
          AppConstants.emulatorDefaultGps,
        ) <=
        15000;
  }

  bool isWithinVietnamBounds(LatLng pos) {
    return pos.latitude >= 8.0 &&
        pos.latitude <= 23.8 &&
        pos.longitude >= 102.0 &&
        pos.longitude <= 110.0;
  }

  double? minDistanceToTripKm(LatLng pos, Trip trip) {
    final refs = <LatLng>[
      ...trip.waypoints.map((w) => w.latLng),
      ...trip.plannedPolyline,
    ];
    if (refs.isEmpty) return null;
    var best = double.infinity;
    for (final r in refs) {
      final km = locationService.distanceKm(pos, r);
      if (km < best) best = km;
    }
    return best.isFinite ? best : null;
  }

  bool isPositionReasonableForTrip(LatLng pos, Trip trip) {
    if (isEmulatorDefaultCoordinate(pos)) return false;
    if (isWithinVietnamBounds(pos)) return true;
    final distKm = minDistanceToTripKm(pos, trip);
    if (distKm != null && distKm > AppConstants.maxDistanceFromRouteKm) {
      return false;
    }
    return distKm != null;
  }

  Future<List<TripTrackPoint>> _sanitizeTrackPointsForTrip(
    Trip trip,
    List<TripTrackPoint> raw,
  ) async {
    if (raw.isEmpty) return raw;
    final badIds = <int>[];
    final nearRoute = <TripTrackPoint>[];

    for (final pt in raw) {
      if (isPositionReasonableForTrip(pt.latLng, trip)) {
        nearRoute.add(pt);
      } else if (pt.id != null) {
        badIds.add(pt.id!);
      }
    }

    // Nếu còn các đoạn tách rời > 50 km, giữ đoạn liền mạch dài/mới nhất
    final clusters = <List<TripTrackPoint>>[];
    for (final pt in nearRoute) {
      if (clusters.isEmpty) {
        clusters.add([pt]);
      } else {
        final distKm =
            locationService.distanceKm(clusters.last.last.latLng, pt.latLng);
        if (distKm > 50.0) {
          clusters.add([pt]);
        } else {
          clusters.last.add(pt);
        }
      }
    }

    var kept = <TripTrackPoint>[];
    if (clusters.isNotEmpty) {
      kept = clusters.first;
      for (final c in clusters.skip(1)) {
        if (c.length >= kept.length) {
          kept = c;
        }
      }
      final keptSet = kept.toSet();
      for (final pt in nearRoute) {
        if (!keptSet.contains(pt) && pt.id != null) {
          badIds.add(pt.id!);
        }
      }
    }

    if (badIds.isNotEmpty) {
      await _db.deleteTrackPointsByIds(badIds);
    }
    return kept;
  }

  Future<List<LatLng>> getRoadSnappedTrackForTrip(int tripId) async {
    final tripIdx = _trips.indexWhere((t) => t.id == tripId);
    final rawPoints = await _db.getTrackPoints(tripId);
    final points = tripIdx != -1
        ? await _sanitizeTrackPointsForTrip(_trips[tripIdx], rawPoints)
        : rawPoints;
    final raw = points.map((e) => e.latLng).toList();
    if (raw.length < 2) return raw;
    return routingService.snapTrackToRoad(raw);
  }

  Future<void> _syncInitialCatalogToMySql() async {
    final ok = await syncService.checkHealth();
    _isServerConnected = ok;
    if (ok) {
      await syncService.syncTollStations(_tollStations);
      for (final trip in _trips) {
        final v = getVehicleById(trip.vehicleId);
        final d = getDriverById(trip.driverId);
        await syncService.pushTrip(
          trip: trip,
          vehiclePlate: v?.plateNumber ?? 'UNKNOWN',
          driverName: d?.fullName ?? '',
        );
      }
      final snapshot = await syncService.fetchLiveSnapshot();
      _remoteLiveVehicles = snapshot.vehicles;
      _remoteTracksByTrip = snapshot.tracksByTrip;
    }
    notifyListeners();
  }

  Future<bool> setServerUrl(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return false;
    _serverUrl = clean;
    syncService.baseUrl = clean;
    await _db.saveSetting('server_url', clean);
    final ok = await testServerConnection();
    if (ok) {
      unawaited(_syncInitialCatalogToMySql());
    }
    return ok;
  }

  Future<bool> testServerConnection() async {
    _isServerConnected = await syncService.checkHealth();
    notifyListeners();
    return _isServerConnected;
  }

  Future<void> refreshRemoteLivePositions() async {
    final snapshot = await syncService.fetchLiveSnapshot();
    if (snapshot.vehicles.isNotEmpty || _remoteLiveVehicles.isNotEmpty) {
      _remoteLiveVehicles = snapshot.vehicles;
      _remoteTracksByTrip = snapshot.tracksByTrip;
      _isServerConnected = true;
      notifyListeners();
    }
  }

  void startRemoteLivePolling() {
    _remotePollTimer?.cancel();
    _remotePollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_serverUrl.trim().isEmpty) return;
      final ok = await syncService.checkHealth();
      if (!ok) {
        if (_isServerConnected) {
          _isServerConnected = false;
          notifyListeners();
        }
        return;
      }
      final snapshot = await syncService.fetchLiveSnapshot();
      _isServerConnected = true;
      _remoteLiveVehicles = snapshot.vehicles;
      _remoteTracksByTrip = snapshot.tracksByTrip;
      notifyListeners();
    });
  }

  void stopRemoteLivePolling() {
    _remotePollTimer?.cancel();
    _remotePollTimer = null;
  }

  Future<void> reloadAll() async {
    _vehicles = await _db.getVehicles();
    _drivers = await _db.getDrivers();
    _tollStations = await _db.getTollStations();
    _trips = await _db.getTrips();
    _tollLogs = await _db.getTollLogs();
    notifyListeners();
  }

  Vehicle? getVehicleById(int id) {
    for (final v in _vehicles) {
      if (v.id == id) return v;
    }
    return null;
  }

  Driver? getDriverById(int id) {
    for (final d in _drivers) {
      if (d.id == id) return d;
    }
    return null;
  }

  List<TripTollLog> getTollLogsForTrip(int tripId) =>
      _tollLogs.where((l) => l.tripId == tripId).toList();

  Future<List<TripTrackPoint>> getTrackPointsForTrip(int tripId) =>
      _db.getTrackPoints(tripId);

  Future<void> clearTripTracks(int tripId) async {
    await _db.clearTrackPoints(tripId);
    _trackPointsByTrip.remove(tripId);
    _snappedByTrip.remove(tripId);
    notifyListeners();
  }

  // ==================== LOCATION ====================
  Future<LatLng?> refreshCurrentLocation() async {
    final result =
        await locationService.ensurePermissionAndGetCurrentPosition();
    if (result.isSuccess && result.position != null) {
      final pos = result.position!;
      if (isEmulatorDefaultCoordinate(pos) || !isWithinVietnamBounds(pos)) {
        _currentDevicePosition = null;
        _locationError =
            'Thiết bị/máy ảo đang trả về GPS ngoài Việt Nam (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}). Hãy mở "..." -> Location trên máy ảo và đặt về TP.HCM (10.7769, 106.7009).';
      } else {
        _currentDevicePosition = pos;
        _locationError = null;
      }
    } else {
      _locationError = result.errorMessage;
    }
    notifyListeners();
    return _currentDevicePosition;
  }

  // ==================== VEHICLE CRUD ====================
  Future<void> saveVehicle(Vehicle vehicle) async {
    if (vehicle.id == null) {
      await _db.insertVehicle(vehicle);
    } else {
      await _db.updateVehicle(vehicle);
    }
    await reloadAll();
  }

  Future<void> deleteVehicle(int id) async {
    await _db.deleteVehicle(id);
    await reloadAll();
  }

  // ==================== DRIVER CRUD ====================
  Future<void> saveDriver(Driver driver) async {
    if (driver.id == null) {
      await _db.insertDriver(driver);
    } else {
      await _db.updateDriver(driver);
    }
    await reloadAll();
  }

  Future<void> deleteDriver(int id) async {
    await _db.deleteDriver(id);
    await reloadAll();
  }

  // ==================== TOLL STATION CRUD ====================
  Future<void> saveTollStation(TollStation station) async {
    if (station.id == null) {
      await _db.insertTollStation(station);
    } else {
      await _db.updateTollStation(station);
    }
    await reloadAll();
    unawaited(syncService.syncTollStations(_tollStations));
  }

  Future<void> deleteTollStation(int id) async {
    await _db.deleteTollStation(id);
    await reloadAll();
  }

  String generateNextTripCode() {
    var maxNum = 1000;
    for (final t in _trips) {
      final match = RegExp(r'^CH-(\d+)$').firstMatch(t.code.trim());
      if (match != null) {
        final n = int.tryParse(match.group(1)!) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    var candidate = 'CH-${maxNum + 1}';
    while (_trips.any((t) => t.code == candidate)) {
      maxNum++;
      candidate = 'CH-${maxNum + 1}';
    }
    return candidate;
  }

  // ==================== TRIP CRUD & LIFECYCLE ====================
  Future<int> saveTrip(Trip trip) async {
    var toSave = trip;
    int id;
    if (toSave.id == null) {
      if (_trips.any((t) => t.code == toSave.code)) {
        toSave = toSave.copyWith(code: generateNextTripCode());
      }
      id = await _db.insertTrip(toSave);
    } else {
      await _db.updateTrip(toSave);
      id = toSave.id!;
    }
    await reloadAll();
    final v = getVehicleById(toSave.vehicleId);
    final d = getDriverById(toSave.driverId);
    unawaited(syncService.pushTrip(
      trip: toSave.copyWith(id: id),
      vehiclePlate: v?.plateNumber ?? 'UNKNOWN',
      driverName: d?.fullName ?? '',
    ));
    return id;
  }

  Future<void> deleteTrip(int id) async {
    final tripIdx = _trips.indexWhere((t) => t.id == id);
    final tripCode = tripIdx != -1 ? _trips[tripIdx].code : null;
    if (isTripTracked(id)) {
      await stopTracking(id);
    }
    await _db.deleteTrip(id);
    await reloadAll();
    if (tripCode != null) {
      unawaited(syncService.deleteTripByCode(tripCode));
    }
  }

  Future<void> startTrip(Trip trip) async {
    if (trip.id == null) return;
    final updated = trip.copyWith(
      status: TripStatus.inProgress,
      startedAt: trip.startedAt ?? DateTime.now(),
    );
    await _db.updateTrip(updated);

    final vehicle = getVehicleById(trip.vehicleId);
    if (vehicle != null) {
      await _db.updateVehicle(vehicle.copyWith(status: VehicleStatus.onTrip));
    }
    final driver = getDriverById(trip.driverId);
    if (driver != null) {
      await _db.updateDriver(driver.copyWith(status: DriverStatus.driving));
    }
    await reloadAll();
    unawaited(syncService.pushTrip(
      trip: updated,
      vehiclePlate: vehicle?.plateNumber ?? 'UNKNOWN',
      driverName: driver?.fullName ?? '',
    ));
  }

  Future<void> completeTrip(Trip trip) async {
    if (trip.id == null) return;
    if (isTripTracked(trip.id)) {
      await stopTracking(trip.id);
    }

    final vehicle = getVehicleById(trip.vehicleId);
    final distanceKm = trip.actualDistanceKm > 0
        ? trip.actualDistanceKm
        : trip.plannedDistanceKm;

    final fuelBreakdown = CostCalculatorService.calculateFuelCost(
      distanceKm: distanceKm,
      consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 10,
      fuelPricePerLiter: trip.fuelPricePerLiter,
    );

    final completedWaypoints =
        trip.waypoints.map((w) => w.copyWith(isCompleted: true)).toList();

    final updated = trip.copyWith(
      status: TripStatus.completed,
      completedAt: DateTime.now(),
      waypoints: completedWaypoints,
      actualDistanceKm: distanceKm,
      actualFuelCostVnd: fuelBreakdown.fuelCostVnd,
    );
    await _db.updateTrip(updated);

    if (vehicle != null) {
      await _db.updateVehicle(
        vehicle.copyWith(
          status: VehicleStatus.available,
          odometerKm: vehicle.odometerKm + distanceKm,
        ),
      );
    }
    final driver = getDriverById(trip.driverId);
    if (driver != null) {
      await _db.updateDriver(driver.copyWith(status: DriverStatus.available));
    }

    await reloadAll();
    final synced = await syncService.pushTrip(
      trip: updated,
      vehiclePlate: vehicle?.plateNumber ?? 'UNKNOWN',
      driverName: driver?.fullName ?? '',
    );
    _isServerConnected = synced;
    if (synced) {
      await refreshRemoteLivePositions();
    } else {
      notifyListeners();
    }
  }

  Future<void> cancelTrip(Trip trip) async {
    if (trip.id == null) return;
    if (isTripTracked(trip.id)) {
      await stopTracking(trip.id);
    }
    final updated = trip.copyWith(status: TripStatus.cancelled);
    await _db.updateTrip(updated);

    final vehicle = getVehicleById(trip.vehicleId);
    if (vehicle != null && vehicle.status == VehicleStatus.onTrip) {
      await _db
          .updateVehicle(vehicle.copyWith(status: VehicleStatus.available));
    }
    final driver = getDriverById(trip.driverId);
    if (driver != null && driver.status == DriverStatus.driving) {
      await _db.updateDriver(driver.copyWith(status: DriverStatus.available));
    }
    await reloadAll();
    final synced = await syncService.pushTrip(
      trip: updated,
      vehiclePlate: vehicle?.plateNumber ?? 'UNKNOWN',
      driverName: driver?.fullName ?? '',
    );
    _isServerConnected = synced;
    if (synced) {
      await refreshRemoteLivePositions();
    } else {
      notifyListeners();
    }
  }

  // ==================== LIVE GPS TRACKING & SIMULATION ====================
  Future<String?> startRealGpsTracking(Trip trip) async {
    if (trip.id == null) return 'Chuyến đi chưa được lưu.';

    final check = await locationService.ensurePermissionAndGetCurrentPosition();
    if (!check.isSuccess) {
      return check.errorMessage;
    }

    final initialPos = check.position;
    if (initialPos != null) {
      if (isEmulatorDefaultCoordinate(initialPos)) {
        return 'Máy ảo đang dùng GPS mặc định tại Mỹ (${initialPos.latitude.toStringAsFixed(4)}, ${initialPos.longitude.toStringAsFixed(4)}). Hãy mở "..." -> Location trên máy ảo và đặt về Việt Nam, hoặc chọn "Mô phỏng chạy".';
      }
      if (!isWithinVietnamBounds(initialPos)) {
        final distFromRouteKm = minDistanceToTripKm(initialPos, trip);
        if (distFromRouteKm == null ||
            distFromRouteKm > AppConstants.maxDistanceFromRouteKm) {
          return 'GPS hiện tại nằm ngoài Việt Nam (${initialPos.latitude.toStringAsFixed(4)}, ${initialPos.longitude.toStringAsFixed(4)}). Hãy đặt lại GPS máy ảo về Việt Nam hoặc chọn "Mô phỏng chạy".';
        }
      }
    }

    if (_gpsTrackingTripId != null) {
      await stopTracking(_gpsTrackingTripId);
    }
    if (_simTimers.containsKey(trip.id)) {
      await stopTracking(trip.id);
    }

    if (trip.status == TripStatus.scheduled) {
      await startTrip(trip);
    }

    var current = _trips.firstWhere((t) => t.id == trip.id, orElse: () => trip);
    if (initialPos != null && current.waypoints.isNotEmpty) {
      final alreadyFromHere =
          current.waypoints.first.name == 'Vị trí xuất phát (GPS)' &&
              locationService.distanceMeters(
                      current.waypoints.first.latLng, initialPos) <=
                  500;
      if (!alreadyFromHere) {
        final startWp = Waypoint(
          name: 'Vị trí xuất phát (GPS)',
          latitude: initialPos.latitude,
          longitude: initialPos.longitude,
          isCompleted: true,
        );
        final destinations = current.waypoints.length >= 2
            ? current.waypoints.sublist(1)
            : current.waypoints;
        final updatedWaypoints = <Waypoint>[
          startWp,
          ...destinations.map((w) => w.copyWith(isCompleted: false)),
        ];
        final opt = await routingService
            .optimizeDeliveryRoute(
              waypoints: updatedWaypoints,
              allTollStations: _tollStations,
            )
            .timeout(
              const Duration(seconds: 6),
              onTimeout: () {
                final fallback =
                    routingService.offlineFallbackRoute(updatedWaypoints);
                return RouteOptimizationResult(
                  originalOrder: updatedWaypoints,
                  optimizedOrder: updatedWaypoints,
                  originalRoute: fallback,
                  optimizedRoute: fallback,
                  originalTolls: const [],
                  optimizedTolls: const [],
                );
              },
            );
        final vehicle = getVehicleById(current.vehicleId);
        final driver = getDriverById(current.driverId);
        final fuelVnd = CostCalculatorService.calculateFuelCost(
          distanceKm: opt.optimizedRoute.distanceKm,
          consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
          fuelPricePerLiter: current.fuelPricePerLiter,
        ).fuelCostVnd;

        current = current.copyWith(
          waypoints: opt.optimizedOrder,
          plannedPolyline: opt.optimizedRoute.polyline,
          plannedDistanceKm: opt.optimizedRoute.distanceKm,
          estimatedDurationMin: opt.optimizedRoute.durationMinutes,
          estimatedFuelCostVnd: fuelVnd,
          actualDistanceKm: 0,
          actualFuelCostVnd: 0,
        );
        await _db.updateTrip(current);
        await _db.clearTrackPoints(current.id!);
        final idx = _trips.indexWhere((t) => t.id == current.id);
        if (idx != -1) {
          _trips[idx] = current;
        }
        unawaited(syncService.pushTrip(
          trip: current,
          vehiclePlate: vehicle?.plateNumber ?? 'UNKNOWN',
          driverName: driver?.fullName ?? '',
        ));
      }
    }

    final hydrated = await ensureRealRoadPolyline(current);
    final tripId = hydrated.id!;
    _gpsTrackingTripId = tripId;
    _focusedTrackingTripId = tripId;
    final sanitized = await _sanitizeTrackPointsForTrip(
      hydrated,
      await _db.getTrackPoints(tripId),
    );
    _trackPointsByTrip[tripId] = sanitized;

    // Nếu vết cũ cách vị trí GPS thật hiện tại > 2km (chuyển từ mô phỏng hoặc vị trí khác), làm mới vết để tránh kẻ đường chéo
    if (sanitized.isNotEmpty &&
        initialPos != null &&
        locationService.distanceMeters(
              sanitized.last.latLng,
              initialPos,
            ) >
            2000) {
      await _db.clearTrackPoints(tripId);
      _trackPointsByTrip[tripId] = [];
    }

    _snappedByTrip[tripId] = [];
    _snappedSourceCounts[tripId] = 0;
    unawaited(_refreshSnappedTrackForTrip(tripId));

    if (initialPos != null) {
      await _recordPointForTrip(tripId, initialPos, 0);
    }

    _gpsSub = locationService
        .getPositionStream(distanceFilterMeters: 8)
        .listen((pos) async {
      if (_gpsTrackingTripId != tripId) return;
      // Lọc nhiễu GPS trong nhà / sai số > 120m để không vẽ vệt cắt chéo nhà
      if (pos.accuracy > AppConstants.maxAcceptableGpsAccuracyMeters) return;

      final candidate = LatLng(pos.latitude, pos.longitude);
      if (!isPositionReasonableForTrip(candidate, hydrated)) return;

      final currentList =
          _trackPointsByTrip[tripId] ?? const <TripTrackPoint>[];
      if (currentList.isNotEmpty) {
        final prev = currentList.last;
        final dtSec =
            DateTime.now().difference(prev.recordedAt).inMilliseconds / 1000.0;
        final jumpMeters =
            locationService.distanceMeters(prev.latLng, candidate);
        if (jumpMeters > 5000.0 || (dtSec > 0 && (jumpMeters / dtSec) > 45.0)) {
          // Nhảy > 5km/lần hoặc > 162 km/h là nhiễu GPS tức thời
          return;
        }
      }

      final speedKmh = (pos.speed >= 0 ? pos.speed : 0) * 3.6;
      await _recordPointForTrip(tripId, candidate, speedKmh);
    });

    notifyListeners();
    return null;
  }

  Future<void> startSimulatedTracking(Trip trip) async {
    if (trip.id == null) return;
    await stopTracking(trip.id);

    var current = _trips.firstWhere((t) => t.id == trip.id, orElse: () => trip);
    if (current.status == TripStatus.scheduled) {
      await startTrip(current);
      current =
          _trips.firstWhere((t) => t.id == trip.id, orElse: () => current);
    }

    final hydrated = await ensureRealRoadPolyline(current);
    final tripId = hydrated.id!;
    final routePoints = _buildDenseSimulationPath(
      hydrated.plannedPolyline.isNotEmpty
          ? hydrated.plannedPolyline
          : hydrated.waypoints.map((w) => w.latLng).toList(),
    );
    if (routePoints.isEmpty) return;

    // Xóa vết GPS cũ/lệch trước khi mô phỏng để không nối chéo từ điểm cũ về đầu tuyến
    await _db.clearTrackPoints(tripId);
    final resetTrip = hydrated.copyWith(
      actualDistanceKm: 0,
      actualFuelCostVnd: 0,
    );
    await _db.updateTrip(resetTrip);
    final resetIdx = _trips.indexWhere((t) => t.id == resetTrip.id);
    if (resetIdx != -1) {
      _trips[resetIdx] = resetTrip;
    }

    _focusedTrackingTripId = tripId;
    _trackPointsByTrip[tripId] = [];
    _snappedByTrip[tripId] = [];
    _snappedSourceCounts[tripId] = 0;
    _simIndices[tripId] = 0;

    // Ghi nhận điểm đầu tiên ngay lập tức
    await _recordPointForTrip(tripId, routePoints.first, 45);
    _simIndices[tripId] = 1;

    final tickMs = routePoints.length > 140 ? 350 : 600;
    _simTimers[tripId] =
        Timer.periodic(Duration(milliseconds: tickMs), (timer) async {
      final idx = _simIndices[tripId] ?? routePoints.length;
      if (!_simTimers.containsKey(tripId) || idx >= routePoints.length) {
        timer.cancel();
        _simTimers.remove(tripId);
        _simIndices.remove(tripId);
        if (_focusedTrackingTripId == tripId) {
          _focusedTrackingTripId = _gpsTrackingTripId ??
              (_simTimers.isNotEmpty ? _simTimers.keys.last : null);
        }
        notifyListeners();
        // Khi mô phỏng chạy hết tuyến, cập nhật tốc độ 0 / tạm dừng trên MySQL
        final latestIdx = _trips.indexWhere((t) => t.id == tripId);
        if (latestIdx != -1 &&
            _trips[latestIdx].status == TripStatus.inProgress) {
          final plate =
              getVehicleById(_trips[latestIdx].vehicleId)?.plateNumber ??
                  'UNKNOWN';
          unawaited(syncService.stopTripTracking(
            tripCode: _trips[latestIdx].code,
            vehiclePlate: plate,
          ));
        }
        return;
      }
      _simIndices[tripId] = idx + 1;
      final nextPoint = routePoints[idx];
      await _recordPointForTrip(tripId, nextPoint, 48);
    });

    notifyListeners();
  }

  Future<void> stopTracking([int? tripId]) async {
    final targetIds = tripId != null
        ? <int>[tripId]
        : <int>{
            if (_gpsTrackingTripId != null) _gpsTrackingTripId!,
            ..._simTimers.keys,
          }.toList();

    for (final id in targetIds) {
      if (_gpsTrackingTripId == id) {
        await _gpsSub?.cancel();
        _gpsSub = null;
        _gpsTrackingTripId = null;
      }
      _simTimers.remove(id)?.cancel();
      _simIndices.remove(id);
      if (_focusedTrackingTripId == id) {
        _focusedTrackingTripId = null;
      }
    }
    _focusedTrackingTripId ??= _gpsTrackingTripId ??
        (_simTimers.isNotEmpty ? _simTimers.keys.last : null);
    notifyListeners();

    for (final id in targetIds) {
      final idx = _trips.indexWhere((t) => t.id == id);
      if (idx != -1) {
        final trip = _trips[idx];
        if (trip.status == TripStatus.inProgress) {
          final plate =
              getVehicleById(trip.vehicleId)?.plateNumber ?? 'UNKNOWN';
          unawaited(syncService.stopTripTracking(
            tripCode: trip.code,
            vehiclePlate: plate,
          ));
        }
      }
    }
  }

  Future<void> recordManualTollPass(Trip trip, TollStation station) async {
    if (trip.id == null || station.id == null) return;
    final alreadyPassed = _tollLogs.any(
      (l) => l.tripId == trip.id && l.tollStationId == station.id,
    );
    if (alreadyPassed) return;

    final vehicle = getVehicleById(trip.vehicleId);
    final fee = station.feeForMultiplier(vehicle?.tollMultiplier ?? 1.0);

    final log = TripTollLog(
      tripId: trip.id!,
      vehicleId: trip.vehicleId,
      tollStationId: station.id!,
      stationName: station.name,
      feeVnd: fee,
      passedAt: DateTime.now(),
      autoDetected: false,
    );
    await _db.insertTollLog(log);

    final updatedTollTotal = trip.totalTollFeeVnd + fee;
    final updatedTrip = trip.copyWith(totalTollFeeVnd: updatedTollTotal);
    await _db.updateTrip(updatedTrip);
    await reloadAll();

    unawaited(syncService.pushTollLog(
      tripCode: updatedTrip.code,
      vehiclePlate: vehicle?.plateNumber ?? 'UNKNOWN',
      log: log,
    ));
  }

  Future<void> _recordPointForTrip(
    int tripId,
    LatLng point,
    double speedKmh,
  ) async {
    final track = TripTrackPoint(
      tripId: tripId,
      latitude: point.latitude,
      longitude: point.longitude,
      speedKmh: speedKmh,
      recordedAt: DateTime.now(),
    );
    await _db.insertTrackPoint(track);
    final updatedList = <TripTrackPoint>[
      ...(_trackPointsByTrip[tripId] ?? const <TripTrackPoint>[]),
      track,
    ];
    _trackPointsByTrip[tripId] = updatedList;
    _currentDevicePosition = point;

    if (isTripSimulating(tripId)) {
      _snappedByTrip[tripId] = updatedList.map((e) => e.latLng).toList();
      _snappedSourceCounts[tripId] = updatedList.length;
    } else if (updatedList.length >= 2) {
      unawaited(_refreshSnappedTrackForTrip(tripId));
    }

    final tripIndex = _trips.indexWhere((t) => t.id == tripId);
    if (tripIndex == -1) {
      notifyListeners();
      return;
    }
    var trip = _trips[tripIndex];
    final vehicle = getVehicleById(trip.vehicleId);

    // Cập nhật quãng đường lưu vết & chi phí xăng thực tế
    final actualKm = locationService.calculatePolylineDistanceKm(
      updatedList.map((e) => e.latLng).toList(),
    );
    final fuelCost = CostCalculatorService.calculateFuelCost(
      distanceKm: actualKm,
      consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 10,
      fuelPricePerLiter: trip.fuelPricePerLiter,
    ).fuelCostVnd;

    // Tự động kiểm tra đi qua trạm thu phí (geofence)
    double addedToll = 0;
    final newlyDetectedLogs = <TripTollLog>[];
    for (final station in _tollStations) {
      if (station.id == null) continue;
      final dist = locationService.distanceMeters(point, station.latLng);
      if (dist <= AppConstants.tollDetectionRadiusMeters) {
        final alreadyLogged = _tollLogs.any(
          (l) => l.tripId == tripId && l.tollStationId == station.id,
        );
        if (!alreadyLogged) {
          final fee = station.feeForMultiplier(vehicle?.tollMultiplier ?? 1.0);
          final log = TripTollLog(
            tripId: tripId,
            vehicleId: trip.vehicleId,
            tollStationId: station.id!,
            stationName: station.name,
            feeVnd: fee,
            passedAt: DateTime.now(),
            autoDetected: true,
          );
          await _db.insertTollLog(log);
          _tollLogs = [log, ..._tollLogs];
          newlyDetectedLogs.add(log);
          addedToll += fee;
        }
      }
    }

    // Tự động đánh dấu hoàn thành điểm dừng nếu xe tới gần (< 500m)
    final updatedWaypoints = trip.waypoints.map((w) {
      if (w.isCompleted) return w;
      final dist = locationService.distanceMeters(point, w.latLng);
      return dist <= 500 ? w.copyWith(isCompleted: true) : w;
    }).toList();

    trip = trip.copyWith(
      actualDistanceKm: actualKm,
      actualFuelCostVnd: fuelCost,
      totalTollFeeVnd: trip.totalTollFeeVnd + addedToll,
      waypoints: updatedWaypoints,
    );
    await _db.updateTrip(trip);
    _trips[tripIndex] = trip;
    notifyListeners();

    // Đẩy tọa độ GPS & trạm BOT mới phát hiện lên MySQL Server (không chặn UI nếu mất mạng)
    final driver = getDriverById(trip.driverId);
    final plate = vehicle?.plateNumber ?? 'UNKNOWN';
    unawaited(_pushTrackingUpdateToMySql(
      trip: trip,
      vehiclePlate: plate,
      driverName: driver?.fullName ?? '',
      point: track,
      newLogs: newlyDetectedLogs,
    ));
  }

  Future<void> _pushTrackingUpdateToMySql({
    required Trip trip,
    required String vehiclePlate,
    required String driverName,
    required TripTrackPoint point,
    required List<TripTollLog> newLogs,
  }) async {
    final latestIdx = _trips.indexWhere((t) => t.id == trip.id);
    final latestTrip = latestIdx != -1 ? _trips[latestIdx] : trip;
    if (latestTrip.status == TripStatus.completed ||
        latestTrip.status == TripStatus.cancelled) {
      return;
    }
    final ok = await syncService.pushTrackPoint(
      trip: latestTrip,
      vehiclePlate: vehiclePlate,
      driverName: driverName,
      point: point,
    );
    if (ok != _isServerConnected) {
      _isServerConnected = ok;
      notifyListeners();
    }
    for (final log in newLogs) {
      await syncService.pushTollLog(
        tripCode: trip.code,
        vehiclePlate: vehiclePlate,
        log: log,
      );
    }
  }

  Future<void> _refreshSnappedTrackForTrip(int tripId) async {
    final pts = _trackPointsByTrip[tripId];
    if (_snappingTripIds.contains(tripId) || pts == null || pts.length < 2) {
      return;
    }
    _snappingTripIds.add(tripId);
    try {
      final sourceCount = pts.length;
      final raw = pts.map((e) => e.latLng).toList();
      final snapped = await routingService.snapTrackToRoad(raw);
      if (snapped.length >= 2 && isTripTracked(tripId)) {
        _snappedByTrip[tripId] = snapped;
        _snappedSourceCounts[tripId] = sourceCount;
        notifyListeners();
      }
    } finally {
      _snappingTripIds.remove(tripId);
    }
  }

  List<LatLng> _buildDenseSimulationPath(List<LatLng> source) {
    if (source.length < 2) return source;
    final dense = <LatLng>[];
    const stepMeters = 180.0;
    for (var i = 0; i < source.length - 1; i++) {
      final a = source[i];
      final b = source[i + 1];
      final dist = locationService.distanceMeters(a, b);
      final steps = (dist / stepMeters).ceil().clamp(1, 25);
      for (var s = 0; s < steps; s++) {
        final t = s / steps;
        dense.add(
          LatLng(
            a.latitude + (b.latitude - a.latitude) * t,
            a.longitude + (b.longitude - a.longitude) * t,
          ),
        );
      }
    }
    dense.add(source.last);
    return dense;
  }

  // ==================== STATISTICS ====================
  List<VehicleCostStat> getVehicleCostStats() {
    return _vehicles.map((vehicle) {
      final vehicleTrips = _trips
          .where((t) =>
              t.vehicleId == vehicle.id && t.status != TripStatus.cancelled)
          .toList();
      final vehicleTollLogs =
          _tollLogs.where((l) => l.vehicleId == vehicle.id).toList();

      double totalDist = 0;
      double totalFuelCost = 0;
      for (final t in vehicleTrips) {
        final km =
            t.actualDistanceKm > 0 ? t.actualDistanceKm : t.plannedDistanceKm;
        totalDist += km;
        totalFuelCost += t.effectiveFuelCost;
      }

      final totalTollFromLogs =
          vehicleTollLogs.fold<double>(0, (sum, l) => sum + l.feeVnd);
      // Nếu có chuyến đi dự kiến có phí trạm nhưng chưa có log thực tế, lấy từ log thực tế cho thống kê trạm đã qua
      final totalLiters = (totalDist * vehicle.fuelConsumptionPer100Km) / 100.0;

      return VehicleCostStat(
        vehicle: vehicle,
        tripCount: vehicleTrips.length,
        totalDistanceKm: totalDist,
        totalTollFeeVnd: totalTollFromLogs,
        tollPassCount: vehicleTollLogs.length,
        totalFuelCostVnd: totalFuelCost,
        totalFuelLiters: totalLiters,
      );
    }).toList();
  }

  double get totalSystemFuelCost =>
      getVehicleCostStats().fold(0, (s, e) => s + e.totalFuelCostVnd);

  double get totalSystemTollCost => _tollLogs.fold(0, (s, e) => s + e.feeVnd);

  double get totalSystemDistanceKm =>
      getVehicleCostStats().fold(0, (s, e) => s + e.totalDistanceKm);

  @override
  void dispose() {
    _gpsSub?.cancel();
    for (final t in _simTimers.values) {
      t.cancel();
    }
    _simTimers.clear();
    _remotePollTimer?.cancel();
    super.dispose();
  }
}
