import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:fleet_delivery_app/models/toll_station.dart';
import 'package:fleet_delivery_app/models/waypoint.dart';
import 'package:fleet_delivery_app/services/routing_service.dart';

void main() {
  group('RoutingService', () {
    final routing = RoutingService();

    test('tối ưu thứ tự các điểm giao hàng giữ nguyên điểm xuất phát', () {
      const waypoints = [
        Waypoint(name: 'Kho Q1', latitude: 10.7769, longitude: 106.7009),
        Waypoint(name: 'Biên Hòa', latitude: 10.9574, longitude: 106.8427),
        Waypoint(name: 'Tân Bình', latitude: 10.8172, longitude: 106.6345),
        Waypoint(name: 'Long Thành', latitude: 10.7905, longitude: 106.9532),
      ];

      final optimized = routing.optimizeWaypointOrderLocal(waypoints);
      expect(optimized.first.name, 'Kho Q1');
      expect(optimized.length, waypoints.length);
    });

    test('phát hiện trạm thu phí nằm dọc theo polyline tuyến đường', () {
      const polyline = [
        LatLng(10.7769, 106.7009),
        LatLng(10.8087, 106.8355),
        LatLng(10.7905, 106.9532),
      ];

      const stations = [
        TollStation(
          id: 1,
          name: 'Trạm Long Phước',
          routeName: 'CT HLD',
          latitude: 10.8088,
          longitude: 106.8356,
          baseFeeVnd: 45000,
        ),
        TollStation(
          id: 2,
          name: 'Trạm ở xa',
          routeName: 'Miền Tây',
          latitude: 10.3600,
          longitude: 106.3600,
          baseFeeVnd: 40000,
        ),
      ];

      final matched = routing.detectTollsAlongPolyline(polyline, stations);
      expect(matched.length, 1);
      expect(matched.first.name, 'Trạm Long Phước');
    });

    test('snapTrackToRoad loại bỏ điểm GPS nhảy xa (máy ảo Mỹ) và khớp đường OSRM',
        () async {
      final client = MockClient((req) async {
        expect(req.url.path, contains('/match/v1/driving/'));
        // Đảm bảo tọa độ Mountain View (-122.084, 37.422) đã bị loại trước khi gọi OSRM
        expect(req.url.toString(), isNot(contains('-122.084')));
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'matchings': [
              {
                'geometry': {
                  'coordinates': [
                    [106.7009, 10.7769],
                    [106.7050, 10.7810],
                    [106.7100, 10.7860],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final mockedRouting = RoutingService(client: client);
      final rawTrack = [
        const LatLng(37.4219983, -122.084), // Tọa độ mặc định máy ảo ở Mỹ
        const LatLng(10.7769, 106.7009),
        const LatLng(10.7810, 106.7050),
        const LatLng(10.7860, 106.7100),
      ];

      final snapped = await mockedRouting.snapTrackToRoad(rawTrack);
      expect(snapped.length, 3);
      expect(snapped.first.latitude, closeTo(10.7769, 0.001));
      expect(snapped.last.longitude, closeTo(106.7100, 0.001));
    });
  });
}
