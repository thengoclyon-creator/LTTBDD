import 'package:latlong2/latlong.dart';

class TripTrackPoint {
  final int? id;
  final int tripId;
  final double latitude;
  final double longitude;
  final double speedKmh;
  final DateTime recordedAt;

  const TripTrackPoint({
    this.id,
    required this.tripId,
    required this.latitude,
    required this.longitude,
    this.speedKmh = 0,
    required this.recordedAt,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'trip_id': tripId,
      'latitude': latitude,
      'longitude': longitude,
      'speed_kmh': speedKmh,
      'recorded_at': recordedAt.toIso8601String(),
    };
  }

  factory TripTrackPoint.fromMap(Map<String, dynamic> map) {
    return TripTrackPoint(
      id: map['id'] as int?,
      tripId: map['trip_id'] as int,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      speedKmh: (map['speed_kmh'] as num?)?.toDouble() ?? 0,
      recordedAt: DateTime.parse(map['recorded_at'] as String),
    );
  }
}
