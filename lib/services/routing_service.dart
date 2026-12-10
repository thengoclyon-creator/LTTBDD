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

  List<String> get _routingServers => const [
        AppConstants.osrmBaseUrl,
        AppConstants.osrmMirrorBaseUrl,
      ];

  /// Tính tuyến đường qua danh sách điểm theo đúng thứ tự bằng OSRM /route/v1/driving.
  /// Thử lần lượt máy chủ chính và máy chủ dự phòng OSM.de để luôn lấy được đường bộ thật.
  /// Chỉ fallback sang đường nối thẳng khi thiết bị hoàn toàn mất mạng.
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

    for (final base in _routingServers) {
      final uri = Uri.parse(
        '$base/route/v1/driving/$coords?overview=full&geometries=geojson',
      );
      try {
        final response = await _client
            .get(uri, headers: {'User-Agent': AppConstants.userAgentPackageName})
            .timeout(const Duration(seconds: 9));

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
        // Thử máy chủ dự phòng tiếp theo
      }
    }

    return _offlineFallbackRoute(waypoints);
  }

  /// Khớp chuỗi tọa độ vết GPS thực tế vào mặt đường thật trên OpenStreetMap
  /// bằng OSRM Map Matching (/match/v1/driving) để tránh đường vẽ cắt ngang nhà dân.
  Future<List<LatLng>> snapTrackToRoad(List<LatLng> rawTrack) async {
    final cleanedTrack = _keepLargestContiguousCluster(rawTrack);
    if (cleanedTrack.length < 2) return cleanedTrack;

    // Lọc bớt các điểm quá sát nhau (< 15m) và giới hạn tối đa 60 điểm mỗi request
    final sampled = <LatLng>[cleanedTrack.first];
    for (var i = 1; i < cleanedTrack.length - 1; i++) {
      if (_distance.as(LengthUnit.Meter, sampled.last, cleanedTrack[i]) >= 15) {
        sampled.add(cleanedTrack[i]);
      }
    }
    if (sampled.last != cleanedTrack.last) {
      sampled.add(cleanedTrack.last);
    }

    final limited = sampled.length > 60
        ? _evenlySample(sampled, 60)
        : sampled;
    if (limited.length < 2) return cleanedTrack;

    final coords =
        limited.map((p) => '${p.longitude},${p.latitude}').join(';');
    final radiuses = List.filled(limited.length, '45').join(';');

    for (final base in _routingServers) {
      final uri = Uri.parse(
        '$base/match/v1/driving/$coords'
        '?overview=full&geometries=geojson&radiuses=$radiuses&gaps=ignore&tidy=true',
      );
      try {
        final response = await _client
            .get(uri, headers: {'User-Agent': AppConstants.userAgentPackageName})
            .timeout(const Duration(seconds: 7));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final matchings = data['matchings'] as List<dynamic>?;
          if (matchings != null && matchings.isNotEmpty) {
            final snapped = <LatLng>[];
            for (final m in matchings) {
              final geom = (m as Map<String, dynamic>)['geometry']
                  as Map<String, dynamic>;
              final rawCoords = geom['coordinates'] as List<dynamic>;
              snapped.addAll(
                rawCoords.map((c) => LatLng(
                      (c[1] as num).toDouble(),
                      (c[0] as num).toDouble(),
                    )),
              );
            }
            if (snapped.length >= 2) return snapped;
          }
        }
      } catch (_) {
        // Thử mirror tiếp theo
      }
    }

    // Nếu Map Matching báo NoMatch (do điểm quá thưa > 500m), nối các điểm qua OSRM Route
    if (limited.length <= 12) {
      final routeRes = await calculateOrderedRoute(
        limited
            .asMap()
            .entries
            .map((e) => Waypoint(
                  name: 'P${e.key}',
                  latitude: e.value.latitude,
                  longitude: e.value.longitude,
                ))
            .toList(),
      );
      if (routeRes.usedOnlineOsrm && routeRes.polyline.length >= 2) {
        return routeRes.polyline;
      }
    }

    return cleanedTrack;
  }

  /// Loại bỏ các điểm nhảy bất thường (> 50 km liên tiếp) và giữ lại cụm lộ trình chính
  List<LatLng> _keepLargestContiguousCluster(List<LatLng> points) {
    if (points.length < 2) return points;
    final clusters = <List<LatLng>>[
      [points.first],
    ];
    for (var i = 1; i < points.length; i++) {
      final prev = clusters.last.last;
      final distKm = _distance.as(LengthUnit.Kilometer, prev, points[i]);
      if (distKm > 50.0) {
        clusters.add([points[i]]);
      } else {
        clusters.last.add(points[i]);
      }
    }
    var best = clusters.first;
    for (final c in clusters.skip(1)) {
      if (c.length >= best.length) {
        best = c;
      }
    }
    return best;
  }

  List<LatLng> _evenlySample(List<LatLng> points, int maxCount) {
    if (points.length <= maxCount) return points;
    final result = <LatLng>[points.first];
    final step = (points.length - 1) / (maxCount - 1);
    for (var i = 1; i < maxCount - 1; i++) {
      result.add(points[(i * step).round()]);
    }
    result.add(points.last);
    return result;
  }

  /// Tối ưu thứ tự các điểm giao hàng từ điểm xuất phát (waypoint[0] cố định là kho/vị trí xe)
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

    final localOptimized = optimizeWaypointOrderLocal(waypoints);
    var optimizedOrder = localOptimized;
    var optimizedRoute = await calculateOrderedRoute(optimizedOrder);

    final osrmTrip = await _tryOsrmTripOptimization(waypoints);
    if (osrmTrip != null &&
        osrmTrip.route.distanceKm < optimizedRoute.distanceKm) {
      optimizedOrder = osrmTrip.orderedWaypoints;
      optimizedRoute = osrmTrip.route;
    }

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

  List<Waypoint> optimizeWaypointOrderLocal(List<Waypoint> waypoints) {
    if (waypoints.length <= 2) return List<Waypoint>.from(waypoints);

    final start = waypoints.first;
    final remaining = waypoints.sublist(1);
    final visited = <Waypoint>[start];
    final pool = List<Waypoint>.from(remaining);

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

    for (final base in _routingServers) {
      final uri = Uri.parse(
        '$base/trip/v1/driving/$coords'
        '?source=first&roundtrip=false&overview=full&geometries=geojson',
      );
      try {
        final response = await _client
            .get(uri, headers: {'User-Agent': AppConstants.userAgentPackageName})
            .timeout(const Duration(seconds: 9));
        if (response.statusCode != 200) continue;

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final trips = data['trips'] as List<dynamic>?;
        final wpMeta = data['waypoints'] as List<dynamic>?;
        if (trips == null || trips.isEmpty || wpMeta == null) continue;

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
        // Thử mirror tiếp theo
      }
    }
    return null;
  }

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
    final roadDistanceKm = _totalAirDistanceKm(waypoints) * 1.25;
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
