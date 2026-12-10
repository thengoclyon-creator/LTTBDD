import 'package:latlong2/latlong.dart';

class TollStation {
  final int? id;
  final String name;
  final String routeName;
  final double latitude;
  final double longitude;
  final double baseFeeVnd; // Phí cơ bản cho xe nhỏ, nhân với tollMultiplier của xe

  const TollStation({
    this.id,
    required this.name,
    required this.routeName,
    required this.latitude,
    required this.longitude,
    required this.baseFeeVnd,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  double feeForMultiplier(double multiplier) =>
      (baseFeeVnd * multiplier / 1000).round() * 1000.0;

  TollStation copyWith({
    int? id,
    String? name,
    String? routeName,
    double? latitude,
    double? longitude,
    double? baseFeeVnd,
  }) {
    return TollStation(
      id: id ?? this.id,
      name: name ?? this.name,
      routeName: routeName ?? this.routeName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      baseFeeVnd: baseFeeVnd ?? this.baseFeeVnd,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'route_name': routeName,
      'latitude': latitude,
      'longitude': longitude,
      'base_fee_vnd': baseFeeVnd,
    };
  }

  factory TollStation.fromMap(Map<String, dynamic> map) {
    return TollStation(
      id: map['id'] as int?,
      name: map['name'] as String,
      routeName: map['route_name'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      baseFeeVnd: (map['base_fee_vnd'] as num).toDouble(),
    );
  }
}
