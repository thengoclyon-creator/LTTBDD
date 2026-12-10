import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/toll_station.dart';
import '../models/trip.dart';
import '../models/trip_toll_log.dart';
import '../models/trip_track_point.dart';

class RemoteLiveVehicle {
  final String vehiclePlate;
  final String tripCode;
  final String driverName;
  final LatLng position;
  final double speedKmh;
  final double actualDistanceKm;
  final double actualFuelCostVnd;
  final double totalTollFeeVnd;
  final String status;
  final DateTime updatedAt;

  const RemoteLiveVehicle({
    required this.vehiclePlate,
    required this.tripCode,
    required this.driverName,
    required this.position,
    required this.speedKmh,
    required this.actualDistanceKm,
    required this.actualFuelCostVnd,
    required this.totalTollFeeVnd,
    required this.status,
    required this.updatedAt,
  });

  factory RemoteLiveVehicle.fromJson(Map<String, dynamic> json) {
    return RemoteLiveVehicle(
      vehiclePlate: json['vehicle_plate'] as String? ?? '',
      tripCode: json['trip_code'] as String? ?? '',
      driverName: json['driver_name'] as String? ?? '',
      position: LatLng(
        (json['latitude'] as num).toDouble(),
        (json['longitude'] as num).toDouble(),
      ),
      speedKmh: (json['speed_kmh'] as num?)?.toDouble() ?? 0,
      actualDistanceKm: (json['actual_distance_km'] as num?)?.toDouble() ?? 0,
      actualFuelCostVnd:
          (json['actual_fuel_cost_vnd'] as num?)?.toDouble() ?? 0,
      totalTollFeeVnd: (json['total_toll_fee_vnd'] as num?)?.toDouble() ?? 0,
      status: json['status'] as String? ?? 'in_progress',
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class RemoteLiveSnapshot {
  final List<RemoteLiveVehicle> vehicles;
  final Map<String, List<LatLng>> tracksByTrip;

  const RemoteLiveSnapshot({
    required this.vehicles,
    required this.tracksByTrip,
  });
}

class SyncService {
  final http.Client _client;
  String baseUrl;

  SyncService({
    http.Client? client,
    required this.baseUrl,
  }) : _client = client ?? http.Client();

  String get _cleanBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Uri _uri(String path) => Uri.parse('$_cleanBaseUrl$path');

  Future<bool> checkHealth() async {
    if (_cleanBaseUrl.isEmpty) return false;
    try {
      final res = await _client
          .get(_uri('/api/health'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return false;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return data['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> pushTrackPoint({
    required Trip trip,
    required String vehiclePlate,
    required String driverName,
    required TripTrackPoint point,
  }) async {
    if (_cleanBaseUrl.isEmpty) return false;
    try {
      final payload = {
        'tripCode': trip.code,
        'title': trip.title,
        'vehiclePlate': vehiclePlate,
        'driverName': driverName,
        'latitude': point.latitude,
        'longitude': point.longitude,
        'speedKmh': point.speedKmh,
        'recordedAt': point.recordedAt.toIso8601String(),
        'actualDistanceKm': trip.actualDistanceKm,
        'actualFuelCostVnd': trip.actualFuelCostVnd,
        'totalTollFeeVnd': trip.totalTollFeeVnd,
        'status': trip.status.value,
        'waypointsJson': trip.toMap()['waypoints_json'],
        'plannedPolylineJson': trip.toMap()['planned_polyline_json'],
      };
      final res = await _client
          .post(
            _uri('/api/tracking/point'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> pushTollLog({
    required String tripCode,
    required String vehiclePlate,
    required TripTollLog log,
  }) async {
    if (_cleanBaseUrl.isEmpty) return false;
    try {
      final payload = {
        'tripCode': tripCode,
        'vehiclePlate': vehiclePlate,
        'tollStationId': log.tollStationId,
        'stationName': log.stationName,
        'feeVnd': log.feeVnd,
        'passedAt': log.passedAt.toIso8601String(),
        'autoDetected': log.autoDetected,
      };
      final res = await _client
          .post(
            _uri('/api/tracking/toll-log'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> pushTrip({
    required Trip trip,
    required String vehiclePlate,
    required String driverName,
  }) async {
    if (_cleanBaseUrl.isEmpty) return false;
    try {
      final map = trip.toMap();
      final payload = {
        'code': trip.code,
        'title': trip.title,
        'vehiclePlate': vehiclePlate,
        'driverName': driverName,
        'scheduledAt': trip.scheduledAt.toIso8601String(),
        'startedAt': trip.startedAt?.toIso8601String(),
        'completedAt': trip.completedAt?.toIso8601String(),
        'status': trip.status.value,
        'waypointsJson': map['waypoints_json'],
        'plannedPolylineJson': map['planned_polyline_json'],
        'plannedDistanceKm': trip.plannedDistanceKm,
        'actualDistanceKm': trip.actualDistanceKm,
        'estimatedDurationMin': trip.estimatedDurationMin,
        'fuelPricePerLiter': trip.fuelPricePerLiter,
        'estimatedFuelCostVnd': trip.estimatedFuelCostVnd,
        'actualFuelCostVnd': trip.actualFuelCostVnd,
        'totalTollFeeVnd': trip.totalTollFeeVnd,
        'notes': trip.notes,
      };
      final res = await _client
          .post(
            _uri('/api/trips/sync'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> syncTollStations(List<TollStation> stations) async {
    if (_cleanBaseUrl.isEmpty || stations.isEmpty) return false;
    try {
      final payload = {
        'stations': stations
            .map((s) => {
                  'id': s.id,
                  'name': s.name,
                  'routeName': s.routeName,
                  'latitude': s.latitude,
                  'longitude': s.longitude,
                  'baseFeeVnd': s.baseFeeVnd,
                })
            .toList(),
      };
      final res = await _client
          .post(
            _uri('/api/toll-stations/sync'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> stopTripTracking({
    required String tripCode,
    required String vehiclePlate,
  }) async {
    if (_cleanBaseUrl.isEmpty) return false;
    try {
      final res = await _client
          .post(
            _uri('/api/tracking/stop'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'tripCode': tripCode,
              'vehiclePlate': vehiclePlate,
            }),
          )
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteTripByCode(String tripCode) async {
    if (_cleanBaseUrl.isEmpty) return false;
    try {
      final res = await _client
          .delete(_uri('/api/trips/${Uri.encodeComponent(tripCode)}'))
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<RemoteLiveSnapshot> fetchLiveSnapshot() async {
    if (_cleanBaseUrl.isEmpty) {
      return const RemoteLiveSnapshot(vehicles: [], tracksByTrip: {});
    }
    try {
      final res = await _client
          .get(_uri('/api/live-positions'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) {
        return const RemoteLiveSnapshot(vehicles: [], tracksByTrip: {});
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = data['liveVehicles'] as List<dynamic>? ?? [];
      final vehicles = list
          .map((e) => RemoteLiveVehicle.fromJson(e as Map<String, dynamic>))
          .where((v) =>
              !(v.position.latitude - 37.4219983).abs().isNaN &&
              !((v.position.latitude - 37.4219983).abs() < 0.2 &&
                  (v.position.longitude + 122.084).abs() < 0.2))
          .toList();

      final rawTracks =
          data['tracksByTrip'] as Map<String, dynamic>? ?? const {};
      final tracksByTrip = <String, List<LatLng>>{};
      rawTracks.forEach((tripCode, value) {
        if (value is List) {
          final pts = <LatLng>[];
          for (final item in value) {
            if (item is Map<String, dynamic>) {
              final lat = (item['latitude'] as num?)?.toDouble();
              final lng = (item['longitude'] as num?)?.toDouble();
              if (lat != null &&
                  lng != null &&
                  !((lat - 37.4219983).abs() < 0.2 &&
                      (lng + 122.084).abs() < 0.2)) {
                pts.add(LatLng(lat, lng));
              }
            }
          }
          if (pts.isNotEmpty) {
            tracksByTrip[tripCode] = pts;
          }
        }
      });

      return RemoteLiveSnapshot(
        vehicles: vehicles,
        tracksByTrip: tracksByTrip,
      );
    } catch (_) {
      return const RemoteLiveSnapshot(vehicles: [], tracksByTrip: {});
    }
  }

  Future<List<RemoteLiveVehicle>> fetchLivePositions() async {
    final snapshot = await fetchLiveSnapshot();
    return snapshot.vehicles;
  }
}
