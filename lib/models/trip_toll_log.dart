class TripTollLog {
  final int? id;
  final int tripId;
  final int vehicleId;
  final int tollStationId;
  final String stationName;
  final double feeVnd;
  final DateTime passedAt;
  final bool autoDetected;

  const TripTollLog({
    this.id,
    required this.tripId,
    required this.vehicleId,
    required this.tollStationId,
    required this.stationName,
    required this.feeVnd,
    required this.passedAt,
    this.autoDetected = true,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'trip_id': tripId,
      'vehicle_id': vehicleId,
      'toll_station_id': tollStationId,
      'station_name': stationName,
      'fee_vnd': feeVnd,
      'passed_at': passedAt.toIso8601String(),
      'auto_detected': autoDetected ? 1 : 0,
    };
  }

  factory TripTollLog.fromMap(Map<String, dynamic> map) {
    return TripTollLog(
      id: map['id'] as int?,
      tripId: map['trip_id'] as int,
      vehicleId: map['vehicle_id'] as int,
      tollStationId: map['toll_station_id'] as int,
      stationName: map['station_name'] as String,
      feeVnd: (map['fee_vnd'] as num).toDouble(),
      passedAt: DateTime.parse(map['passed_at'] as String),
      autoDetected: (map['auto_detected'] as int? ?? 1) == 1,
    );
  }
}
