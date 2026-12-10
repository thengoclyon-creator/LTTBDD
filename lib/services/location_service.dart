import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class LocationResult {
  final LatLng? position;
  final String? errorMessage;

  const LocationResult({this.position, this.errorMessage});
  bool get isSuccess => position != null;
}

class LocationService {
  static const Distance _distance = Distance();

  Future<LocationResult> ensurePermissionAndGetCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const LocationResult(
        errorMessage: 'Dịch vụ định vị GPS trên điện thoại đang tắt.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return const LocationResult(
          errorMessage: 'Quyền truy cập vị trí bị từ chối.',
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return const LocationResult(
        errorMessage:
            'Quyền vị trí bị từ chối vĩnh viễn. Vui lòng bật trong Cài đặt ứng dụng.',
      );
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return LocationResult(position: LatLng(pos.latitude, pos.longitude));
    } catch (_) {
      try {
        // Fallback sang Wi-Fi / mạng di động khi đứng trong nhà
        final coarse = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
        return LocationResult(
          position: LatLng(coarse.latitude, coarse.longitude),
        );
      } catch (e) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          return LocationResult(
            position: LatLng(last.latitude, last.longitude),
          );
        }
        return LocationResult(
          errorMessage: 'Không thể lấy tọa độ GPS hiện tại: $e',
        );
      }
    }
  }

  Stream<Position> getPositionStream({int distanceFilterMeters = 8}) {
    late final LocationSettings settings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: distanceFilterMeters,
        intervalDuration: const Duration(seconds: 2),
      );
    } else {
      settings = LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: distanceFilterMeters,
      );
    }
    return Geolocator.getPositionStream(locationSettings: settings);
  }

  double distanceMeters(LatLng a, LatLng b) {
    return _distance.as(LengthUnit.Meter, a, b);
  }

  double distanceKm(LatLng a, LatLng b) {
    return _distance.as(LengthUnit.Kilometer, a, b);
  }

  double calculatePolylineDistanceKm(List<LatLng> points) {
    if (points.length < 2) return 0;
    double totalMeters = 0;
    for (var i = 0; i < points.length - 1; i++) {
      totalMeters += distanceMeters(points[i], points[i + 1]);
    }
    return totalMeters / 1000.0;
  }
}
