import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../core/constants/app_constants.dart';
import '../models/toll_station.dart';
import '../models/waypoint.dart';

class RouteCalculationResult {
  final List<LatLng> polyline;
  final double distanceKm;
  final double durationMinutes;
  final bool usedOnlineOsrm;

  const RouteCalculationResult({
    required this.polyline,
    required this.distanceKm,
    required this.durationMinutes,
    required this.usedOnlineOsrm,
  });
}

class RouteOptimizationResult {
  final List<Waypoint> originalOrder;
  final List<Waypoint> optimizedOrder;
  final RouteCalculationResult originalRoute;
  final RouteCalculationResult optimizedRoute;
  final List<TollStation> originalTolls;
  final List<TollStation> optimizedTolls;

  const RouteOptimizationResult({
    required this.originalOrder,
    required this.optimizedOrder,
    required this.originalRoute,
    required this.optimizedRoute,
    required this.originalTolls,
    required this.optimizedTolls,
  });

  double get savedDistanceKm =>
      max(0, originalRoute.distanceKm - optimizedRoute.distanceKm);

  double get savedDurationMinutes =>
      max(0, originalRoute.durationMinutes - optimizedRoute.durationMinutes);
}

class RoutingService {
  static const Distance _distance = Distance();
  final http.Client _client;

  RoutingService({http.Client? client}) : _client = client ?? http.Client();

  /// Tính tuyến đường qua danh sách điểm theo đúng thứ tự bằng OSRM /route/v1/driving.
  /// Nếu mất mạng hoặc OSRM lỗi, tự động fallback về đường nối trực tiếp nhân hệ số thực tế 1.25.
  Future<RouteCalculationResult> calculateOrderedRoute(
    List<Waypoint> waypoints,
  ) async {
    if (waypoints.length < 2) {
      return RouteCalculationResult(
        polyline: waypoints.map((e) => e.latLng).toList(),
        distanceKm: 0,
        durationMinutes: 0,
        usedOnlineOsrm: false,
      );
    }

    final coords =
        waypoints.map((w) => '${w.longitude},${w.latitude}').join(';');
    final uri = Uri.parse(
      '${AppConstants.osrmBaseUrl}/route/v1/driving/$coords'
      '?overview=full&geometries=geojson',
    );

    try {
      final response = await _client
          .get(uri, headers: {'User-Agent': AppConstants.userAgentPackageName})
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes.first as Map<String, dynamic>;
          final geometry = route['geometry'] as Map<String, dynamic>;
          final rawCoords = geometry['coordinates'] as List<dynamic>;
          final polyline = rawCoords
              .map((c) => LatLng(
                    (c[1] as num).toDouble(),
                    (c[0] as num).toDouble(),
                  ))
              .toList();

          final distanceKm = ((route['distance'] as num).toDouble()) / 1000.0;
          final durationMin = ((route['duration'] as num).toDouble()) / 60.0;

          return RouteCalculationResult(
            polyline: polyline,
            distanceKm: distanceKm,
            durationMinutes: durationMin,
            usedOnlineOsrm: true,
          );
        }
      }
    } catch (_) {
      // Fallback sang tính toán nội bộ offline bên dưới
    }

    return _offlineFallbackRoute(waypoints);
  }

  /// Tối ưu thứ tự các điểm giao hàng từ điểm xuất phát (waypoint[0] cố định là kho/vị trí xe)
  /// Kết hợp OSRM /trip/v1/driving (nếu có mạng) và thuật toán TSP Nearest-Neighbor + 2-opt nội bộ.
  Future<RouteOptimizationResult> optimizeDeliveryRoute({
    required List<Waypoint> waypoints,
    required List<TollStation> allTollStations,
  }) async {
    final originalRoute = await calculateOrderedRoute(waypoints);
    final originalTolls = detectTollsAlongPolyline(
      originalRoute.polyline,
      allTollStations,
    );

    if (waypoints.length <= 2) {
      return RouteOptimizationResult(
        originalOrder: waypoints,
        optimizedOrder: waypoints,
        originalRoute: originalRoute,
        optimizedRoute: originalRoute,
        originalTolls: originalTolls,
        optimizedTolls: originalTolls,
      );
    }

    // Bước 1: Dùng thuật toán TSP Nearest Neighbor + 2-opt tìm thứ tự tối ưu
    final localOptimized = optimizeWaypointOrderLocal(waypoints);
    var optimizedOrder = localOptimized;
    var optimizedRoute = await calculateOrderedRoute(optimizedOrder);

    // Bước 2: Thử gọi OSRM Trip API nếu có thể để đối chiếu kết quả tốt nhất
    final osrmTrip = await _tryOsrmTripOptimization(waypoints);
    if (osrmTrip != null &&
        osrmTrip.route.distanceKm < optimizedRoute.distanceKm) {
      optimizedOrder = osrmTrip.orderedWaypoints;
      optimizedRoute = osrmTrip.route;
    }

    // Đảm bảo không trả về kết quả tệ hơn thứ tự ban đầu
    if (optimizedRoute.distanceKm >= originalRoute.distanceKm) {
      optimizedOrder = waypoints;
      optimizedRoute = originalRoute;
    }

    final optimizedTolls = detectTollsAlongPolyline(
      optimizedRoute.polyline,
      allTollStations,
    );

    return RouteOptimizationResult(
      originalOrder: waypoints,
      optimizedOrder: optimizedOrder,
      originalRoute: originalRoute,
      optimizedRoute: optimizedRoute,
      originalTolls: originalTolls,
      optimizedTolls: optimizedTolls,
    );
  }

  /// Thuật toán TSP thuần Dart: giữ nguyên điểm xuất phát (index 0),
  /// dùng Nearest Neighbor để tạo nghiệm ban đầu rồi cải thiện bằng 2-opt.
  List<Waypoint> optimizeWaypointOrderLocal(List<Waypoint> waypoints) {
    if (waypoints.length <= 2) return List<Waypoint>.from(waypoints);

    final start = waypoints.first;
    final remaining = waypoints.sublist(1);
    final visited = <Waypoint>[start];
    final pool = List<Waypoint>.from(remaining);

    // Nearest Neighbor
    var current = start;
    while (pool.isNotEmpty) {
      var bestIdx = 0;
      var bestDist = double.infinity;
      for (var i = 0; i < pool.length; i++) {
        final d = _haversineKm(current.latLng, pool[i].latLng);
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      current = pool.removeAt(bestIdx);
      visited.add(current);
    }

    // 2-opt refinement (giữ cố định index 0 là điểm xuất phát)
    var improved = true;
    var bestRoute = visited;
    var bestLength = _totalAirDistanceKm(bestRoute);

    while (improved) {
      improved = false;
      for (var i = 1; i < bestRoute.length - 1; i++) {
        for (var j = i + 1; j < bestRoute.length; j++) {
          final candidate = [
            ...bestRoute.sublist(0, i),
            ...bestRoute.sublist(i, j + 1).reversed,
            ...bestRoute.sublist(j + 1),
          ];
          final candidateLength = _totalAirDistanceKm(candidate);
          if (candidateLength + 1e-6 < bestLength) {
            bestRoute = candidate;
            bestLength = candidateLength;
            improved = true;
          }
        }
      }
    }

    return bestRoute;
  }

  Future<({List<Waypoint> orderedWaypoints, RouteCalculationResult route})?>
      _tryOsrmTripOptimization(List<Waypoint> waypoints) async {
    final coords =
        waypoints.map((w) => '${w.longitude},${w.latitude}').join(';');
    final uri = Uri.parse(
      '${AppConstants.osrmBaseUrl}/trip/v1/driving/$coords'
      '?source=first&roundtrip=false&overview=full&geometries=geojson',
    );

    try {
      final response = await _client
          .get(uri, headers: {'User-Agent': AppConstants.userAgentPackageName})
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final trips = data['trips'] as List<dynamic>?;
      final wpMeta = data['waypoints'] as List<dynamic>?;
      if (trips == null || trips.isEmpty || wpMeta == null) return null;

      final trip = trips.first as Map<String, dynamic>;
      final geometry = trip['geometry'] as Map<String, dynamic>;
      final rawCoords = geometry['coordinates'] as List<dynamic>;
      final polyline = rawCoords
          .map((c) => LatLng(
                (c[1] as num).toDouble(),
                (c[0] as num).toDouble(),
              ))
          .toList();

      final indexed = <({int tripIndex, Waypoint wp})>[];
      for (var i = 0; i < waypoints.length && i < wpMeta.length; i++) {
        final meta = wpMeta[i] as Map<String, dynamic>;
        final tripIndex = meta['waypoint_index'] as int;
        indexed.add((tripIndex: tripIndex, wp: waypoints[i]));
      }
      indexed.sort((a, b) => a.tripIndex.compareTo(b.tripIndex));

      return (
        orderedWaypoints: indexed.map((e) => e.wp).toList(),
        route: RouteCalculationResult(
          polyline: polyline,
          distanceKm: ((trip['distance'] as num).toDouble()) / 1000.0,
          durationMinutes: ((trip['duration'] as num).toDouble()) / 60.0,
          usedOnlineOsrm: true,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Phát hiện các trạm thu phí nằm dọc theo polyline tuyến đường (trong bán kính cho phép).
  List<TollStation> detectTollsAlongPolyline(
    List<LatLng> polyline,
    List<TollStation> stations, {
    double thresholdMeters = AppConstants.tollDetectionRadiusMeters,
  }) {
    if (polyline.isEmpty || stations.isEmpty) return [];

    final matched = <({TollStation station, int firstSegmentIndex})>[];

    for (final station in stations) {
      var minDistance = double.infinity;
      var bestSegIndex = 0;

      if (polyline.length == 1) {
        minDistance = _distance.as(
          LengthUnit.Meter,
          station.latLng,
          polyline.first,
        );
      } else {
        for (var i = 0; i < polyline.length - 1; i++) {
          final dist = _pointToSegmentDistanceMeters(
            station.latLng,
            polyline[i],
            polyline[i + 1],
          );
          if (dist < minDistance) {
            minDistance = dist;
            bestSegIndex = i;
          }
        }
      }

      if (minDistance <= thresholdMeters) {
        matched.add((station: station, firstSegmentIndex: bestSegIndex));
      }
    }

    matched.sort((a, b) => a.firstSegmentIndex.compareTo(b.firstSegmentIndex));
    return matched.map((e) => e.station).toList();
  }

  RouteCalculationResult _offlineFallbackRoute(List<Waypoint> waypoints) {
    final points = waypoints.map((w) => w.latLng).toList();
    // Đường bộ thực tế thường dài hơn đường chim bay ~ 1.25 lần
    final roadDistanceKm = _totalAirDistanceKm(waypoints) * 1.25;
    // Tốc độ trung bình nội đô & quốc lộ ~ 42 km/h
    final durationMin = (roadDistanceKm / 42.0) * 60.0;

    return RouteCalculationResult(
      polyline: points,
      distanceKm: roadDistanceKm,
      durationMinutes: durationMin,
      usedOnlineOsrm: false,
    );
  }

  double _totalAirDistanceKm(List<Waypoint> waypoints) {
    double sum = 0;
    for (var i = 0; i < waypoints.length - 1; i++) {
      sum += _haversineKm(waypoints[i].latLng, waypoints[i + 1].latLng);
    }
    return sum;
  }

  double _haversineKm(LatLng a, LatLng b) {
    return _distance.as(LengthUnit.Kilometer, a, b);
  }

  double _pointToSegmentDistanceMeters(LatLng p, LatLng a, LatLng b) {
    // Chiếu cục bộ sang mặt phẳng mét gần điểm p để tính khoảng cách đoạn thẳng chính xác
    const metersPerDegLat = 111320.0;
    final metersPerDegLng = 111320.0 * cos(p.latitude * pi / 180.0);

    final ax = (a.longitude - p.longitude) * metersPerDegLng;
    final ay = (a.latitude - p.latitude) * metersPerDegLat;
    final bx = (b.longitude - p.longitude) * metersPerDegLng;
    final by = (b.latitude - p.latitude) * metersPerDegLat;

    final dx = bx - ax;
    final dy = by - ay;
    final lenSq = dx * dx + dy * dy;

    if (lenSq == 0) return sqrt(ax * ax + ay * ay);

    var t = -(ax * dx + ay * dy) / lenSq;
    t = t.clamp(0.0, 1.0);

    final projX = ax + t * dx;
    final projY = ay + t * dy;
    return sqrt(projX * projX + projY * projY);
  }
}
