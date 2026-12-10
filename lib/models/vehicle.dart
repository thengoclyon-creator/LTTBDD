enum VehicleStatus {
  available('available', 'Sẵn sàng'),
  onTrip('on_trip', 'Đang giao hàng'),
  maintenance('maintenance', 'Bảo trì');

  const VehicleStatus(this.value, this.label);
  final String value;
  final String label;

  static VehicleStatus fromValue(String value) {
    return VehicleStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => VehicleStatus.available,
    );
  }
}

enum FuelType {
  gasoline('gasoline', 'Xăng RON 95'),
  diesel('diesel', 'Dầu Diesel');

  const FuelType(this.value, this.label);
  final String value;
  final String label;

  static FuelType fromValue(String value) {
    return FuelType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => FuelType.gasoline,
    );
  }
}

class Vehicle {
  final int? id;
  final String plateNumber;
  final String name;
  final String vehicleType;
  final double capacityTons;
  final double fuelConsumptionPer100Km; // Lít / 100 km
  final FuelType fuelType;
  final double tollMultiplier; // Hệ số phí trạm theo tải trọng (1.0, 1.4, 2.0)
  final double odometerKm;
  final VehicleStatus status;
  final String? phoneDeviceId; // Điện thoại gắn trên xe

  const Vehicle({
    this.id,
    required this.plateNumber,
    required this.name,
    required this.vehicleType,
    required this.capacityTons,
    required this.fuelConsumptionPer100Km,
    required this.fuelType,
    this.tollMultiplier = 1.0,
    this.odometerKm = 0,
    this.status = VehicleStatus.available,
    this.phoneDeviceId,
  });

  Vehicle copyWith({
    int? id,
    String? plateNumber,
    String? name,
    String? vehicleType,
    double? capacityTons,
    double? fuelConsumptionPer100Km,
    FuelType? fuelType,
    double? tollMultiplier,
    double? odometerKm,
    VehicleStatus? status,
    String? phoneDeviceId,
  }) {
    return Vehicle(
      id: id ?? this.id,
      plateNumber: plateNumber ?? this.plateNumber,
      name: name ?? this.name,
      vehicleType: vehicleType ?? this.vehicleType,
      capacityTons: capacityTons ?? this.capacityTons,
      fuelConsumptionPer100Km:
          fuelConsumptionPer100Km ?? this.fuelConsumptionPer100Km,
      fuelType: fuelType ?? this.fuelType,
      tollMultiplier: tollMultiplier ?? this.tollMultiplier,
      odometerKm: odometerKm ?? this.odometerKm,
      status: status ?? this.status,
      phoneDeviceId: phoneDeviceId ?? this.phoneDeviceId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'plate_number': plateNumber,
      'name': name,
      'vehicle_type': vehicleType,
      'capacity_tons': capacityTons,
      'fuel_consumption_per_100km': fuelConsumptionPer100Km,
      'fuel_type': fuelType.value,
      'toll_multiplier': tollMultiplier,
      'odometer_km': odometerKm,
      'status': status.value,
      'phone_device_id': phoneDeviceId,
    };
  }

  factory Vehicle.fromMap(Map<String, dynamic> map) {
    return Vehicle(
      id: map['id'] as int?,
      plateNumber: map['plate_number'] as String,
      name: map['name'] as String,
      vehicleType: map['vehicle_type'] as String,
      capacityTons: (map['capacity_tons'] as num).toDouble(),
      fuelConsumptionPer100Km:
          (map['fuel_consumption_per_100km'] as num).toDouble(),
      fuelType: FuelType.fromValue(map['fuel_type'] as String),
      tollMultiplier: (map['toll_multiplier'] as num?)?.toDouble() ?? 1.0,
      odometerKm: (map['odometer_km'] as num?)?.toDouble() ?? 0,
      status: VehicleStatus.fromValue(map['status'] as String),
      phoneDeviceId: map['phone_device_id'] as String?,
    );
  }
}
