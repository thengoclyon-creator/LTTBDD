import 'dart:convert';
import 'package:latlong2/latlong.dart';

class Waypoint {
  final String name;
  final double latitude;
  final double longitude;
  final bool isCompleted;

  const Waypoint({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.isCompleted = false,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  Waypoint copyWith({
    String? name,
    double? latitude,
    double? longitude,
    bool? isCompleted,
  }) {
    return Waypoint(
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'isCompleted': isCompleted,
      };

  factory Waypoint.fromJson(Map<String, dynamic> json) => Waypoint(
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        isCompleted: json['isCompleted'] as bool? ?? false,
      );

  static String encodeList(List<Waypoint> points) =>
      jsonEncode(points.map((e) => e.toJson()).toList());

  static List<Waypoint> decodeList(String raw) {
    if (raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Waypoint.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
