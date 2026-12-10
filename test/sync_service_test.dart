import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:fleet_delivery_app/models/trip.dart';
import 'package:fleet_delivery_app/models/trip_track_point.dart';
import 'package:fleet_delivery_app/models/waypoint.dart';
import 'package:fleet_delivery_app/services/sync_service.dart';

void main() {
  group('SyncService (MySQL REST API)', () {
    test('checkHealth trả về true khi server MySQL phản hồi ok', () async {
      final client = MockClient((req) async {
        expect(req.url.path, '/api/health');
        return http.Response(
          jsonEncode({'ok': true, 'mysql': 'connected'}),
          200,
        );
      });

      final service = SyncService(
        client: client,
        baseUrl: 'http://192.168.0.148:3000/',
      );
      expect(await service.checkHealth(), isTrue);
    });

    test('pushTrackPoint gửi đúng payload tọa độ GPS và chi phí', () async {
      late Map<String, dynamic> captured;
      final client = MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/api/tracking/point');
        captured = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final service = SyncService(
        client: client,
        baseUrl: 'http://192.168.0.148:3000',
      );

      final trip = Trip(
        id: 1,
        code: 'CH-1003',
        title: 'Test tuyến',
        vehicleId: 1,
        driverId: 1,
        scheduledAt: DateTime(2026, 12, 10, 15, 0),
        status: TripStatus.inProgress,
        waypoints: const [
          Waypoint(name: 'Kho Q1', latitude: 10.7769, longitude: 106.7009),
        ],
        actualDistanceKm: 12.5,
        actualFuelCostVnd: 25000,
        totalTollFeeVnd: 30000,
      );

      final point = TripTrackPoint(
        tripId: 1,
        latitude: 10.7812,
        longitude: 106.7155,
        speedKmh: 45,
        recordedAt: DateTime(2026, 12, 10, 15, 5),
      );

      final ok = await service.pushTrackPoint(
        trip: trip,
        vehiclePlate: '51A-902.34',
        driverName: 'Lê Hoàng Nam',
        point: point,
      );

      expect(ok, isTrue);
      expect(captured['tripCode'], 'CH-1003');
      expect(captured['vehiclePlate'], '51A-902.34');
      expect(captured['latitude'], 10.7812);
      expect(captured['longitude'], 106.7155);
      expect(captured['speedKmh'], 45);
    });

    test('fetchLivePositions parse danh sách vị trí xe từ MySQL', () async {
      final client = MockClient((req) async {
        expect(req.url.path, '/api/live-positions');
        return http.Response(
          jsonEncode({
            'ok': true,
            'liveVehicles': [
              {
                'vehicle_plate': '51A-902.34',
                'trip_code': 'CH-1003',
                'driver_name': 'Lê Hoàng Nam',
                'latitude': 10.7812,
                'longitude': 106.7155,
                'speed_kmh': 48,
                'actual_distance_km': 14.2,
                'actual_fuel_cost_vnd': 28000,
                'total_toll_fee_vnd': 30000,
                'status': 'in_progress',
                'updated_at': '2026-12-10T15:05:00.000Z',
              }
            ]
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = SyncService(
        client: client,
        baseUrl: 'http://192.168.0.148:3000',
      );
      final list = await service.fetchLivePositions();
      expect(list.length, 1);
      expect(list.first.vehiclePlate, '51A-902.34');
      expect(list.first.position.latitude, 10.7812);
      expect(list.first.speedKmh, 48);
    });

    test('fetchLiveSnapshot parse tracksByTrip và lọc tọa độ máy ảo Mỹ',
        () async {
      final client = MockClient((req) async {
        expect(req.url.path, '/api/live-positions');
        return http.Response(
          jsonEncode({
            'ok': true,
            'liveVehicles': [
              {
                'vehicle_plate': '51C-845.12',
                'trip_code': 'CH-1001',
                'driver_name': 'Nguyễn Minh Tuấn',
                'latitude': 10.7912,
                'longitude': 106.7255,
                'speed_kmh': 36,
                'actual_distance_km': 5.4,
                'actual_fuel_cost_vnd': 11000,
                'total_toll_fee_vnd': 0,
                'status': 'in_progress',
                'updated_at': '2026-12-10T15:05:00.000Z',
              },
              {
                'vehicle_plate': '51A-902.34',
                'trip_code': 'CH-1003',
                'driver_name': 'Emulator US',
                'latitude': 37.4219983,
                'longitude': -122.084,
                'speed_kmh': 0,
                'actual_distance_km': 0,
                'actual_fuel_cost_vnd': 0,
                'total_toll_fee_vnd': 0,
                'status': 'in_progress',
                'updated_at': '2026-12-10T15:05:00.000Z',
              }
            ],
            'tracksByTrip': {
              'CH-1001': [
                {'latitude': 10.7769, 'longitude': 106.7009},
                {'latitude': 37.4219983, 'longitude': -122.084},
                {'latitude': 10.7912, 'longitude': 106.7255},
              ]
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = SyncService(
        client: client,
        baseUrl: 'http://192.168.0.148:3000',
      );
      final snapshot = await service.fetchLiveSnapshot();
      expect(snapshot.vehicles.length, 1);
      expect(snapshot.vehicles.first.vehiclePlate, '51C-845.12');
      expect(snapshot.tracksByTrip['CH-1001']?.length, 2);
    });
  });
}
