import 'dart:convert';
import 'package:latlong2/latlong.dart';
import 'waypoint.dart';

enum TripStatus {
  scheduled('scheduled', 'Đã lên lịch'),
  inProgress('in_progress', 'Đang chạy'),
  completed('completed', 'Hoàn thành'),
  cancelled('cancelled', 'Đã hủy');

  const TripStatus(this.value, this.label);
  final String value;
  final String label;

  static TripStatus fromValue(String value) {
    return TripStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => TripStatus.scheduled,
    );
  }
}

class Trip {
  final int? id;
  final String code;
  final String title;
  final int vehicleId;
  final int driverId;
  final DateTime scheduledAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final TripStatus status;
  final List<Waypoint> waypoints;
  final List<LatLng> plannedPolyline;
  final double plannedDistanceKm;
  final double actualDistanceKm;
  final double estimatedDurationMin;
  final double fuelPricePerLiter;
  final double estimatedFuelCostVnd;
  final double actualFuelCostVnd;
  final double totalTollFeeVnd;
  final String? notes;

  const Trip({
    this.id,
    required this.code,
    required this.title,
    required this.vehicleId,
    required this.driverId,
    required this.scheduledAt,
    this.startedAt,
    this.completedAt,
    this.status = TripStatus.scheduled,
    required this.waypoints,
    this.plannedPolyline = const [],
    this.plannedDistanceKm = 0,
    this.actualDistanceKm = 0,
    this.estimatedDurationMin = 0,
    this.fuelPricePerLiter = 21500,
    this.estimatedFuelCostVnd = 0,
    this.actualFuelCostVnd = 0,
    this.totalTollFeeVnd = 0,
    this.notes,
  });

  double get effectiveFuelCost =>
      actualFuelCostVnd > 0 ? actualFuelCostVnd : estimatedFuelCostVnd;

  double get totalOperatingCost => effectiveFuelCost + totalTollFeeVnd;

  Trip copyWith({
    int? id,
    String? code,
    String? title,
    int? vehicleId,
    int? driverId,
    DateTime? scheduledAt,
    DateTime? startedAt,
    DateTime? completedAt,
    TripStatus? status,
    List<Waypoint>? waypoints,
    List<LatLng>? plannedPolyline,
    double? plannedDistanceKm,
    double? actualDistanceKm,
    double? estimatedDurationMin,
    double? fuelPricePerLiter,
    double? estimatedFuelCostVnd,
    double? actualFuelCostVnd,
    double? totalTollFeeVnd,
    String? notes,
  }) {
    return Trip(
      id: id ?? this.id,
      code: code ?? this.code,
      title: title ?? this.title,
      vehicleId: vehicleId ?? this.vehicleId,
      driverId: driverId ?? this.driverId,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      status: status ?? this.status,
      waypoints: waypoints ?? this.waypoints,
      plannedPolyline: plannedPolyline ?? this.plannedPolyline,
      plannedDistanceKm: plannedDistanceKm ?? this.plannedDistanceKm,
      actualDistanceKm: actualDistanceKm ?? this.actualDistanceKm,
      estimatedDurationMin: estimatedDurationMin ?? this.estimatedDurationMin,
      fuelPricePerLiter: fuelPricePerLiter ?? this.fuelPricePerLiter,
      estimatedFuelCostVnd: estimatedFuelCostVnd ?? this.estimatedFuelCostVnd,
      actualFuelCostVnd: actualFuelCostVnd ?? this.actualFuelCostVnd,
      totalTollFeeVnd: totalTollFeeVnd ?? this.totalTollFeeVnd,
      notes: notes ?? this.notes,
    );
  }

  static String encodePolyline(List<LatLng> points) => jsonEncode(
        points.map((p) => [p.latitude, p.longitude]).toList(),
      );

  static List<LatLng> decodePolyline(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => LatLng(
              (e[0] as num).toDouble(),
              (e[1] as num).toDouble(),
            ))
        .toList();
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'code': code,
      'title': title,
      'vehicle_id': vehicleId,
      'driver_id': driverId,
      'scheduled_at': scheduledAt.toIso8601String(),
      'started_at': startedAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'status': status.value,
      'waypoints_json': Waypoint.encodeList(waypoints),
      'planned_polyline_json': encodePolyline(plannedPolyline),
      'planned_distance_km': plannedDistanceKm,
      'actual_distance_km': actualDistanceKm,
      'estimated_duration_min': estimatedDurationMin,
      'fuel_price_per_liter': fuelPricePerLiter,
      'estimated_fuel_cost_vnd': estimatedFuelCostVnd,
      'actual_fuel_cost_vnd': actualFuelCostVnd,
      'total_toll_fee_vnd': totalTollFeeVnd,
      'notes': notes,
    };
  }

  factory Trip.fromMap(Map<String, dynamic> map) {
    return Trip(
      id: map['id'] as int?,
      code: map['code'] as String,
      title: map['title'] as String,
      vehicleId: map['vehicle_id'] as int,
      driverId: map['driver_id'] as int,
      scheduledAt: DateTime.parse(map['scheduled_at'] as String),
      startedAt: map['started_at'] != null
          ? DateTime.parse(map['started_at'] as String)
          : null,
      completedAt: map['completed_at'] != null
          ? DateTime.parse(map['completed_at'] as String)
          : null,
      status: TripStatus.fromValue(map['status'] as String),
      waypoints: Waypoint.decodeList(map['waypoints_json'] as String? ?? '[]'),
      plannedPolyline: decodePolyline(map['planned_polyline_json'] as String?),
      plannedDistanceKm: (map['planned_distance_km'] as num?)?.toDouble() ?? 0,
      actualDistanceKm: (map['actual_distance_km'] as num?)?.toDouble() ?? 0,
      estimatedDurationMin:
          (map['estimated_duration_min'] as num?)?.toDouble() ?? 0,
      fuelPricePerLiter:
          (map['fuel_price_per_liter'] as num?)?.toDouble() ?? 21500,
      estimatedFuelCostVnd:
          (map['estimated_fuel_cost_vnd'] as num?)?.toDouble() ?? 0,
      actualFuelCostVnd:
          (map['actual_fuel_cost_vnd'] as num?)?.toDouble() ?? 0,
      totalTollFeeVnd: (map['total_toll_fee_vnd'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String?,
    );
  }
}
