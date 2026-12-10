enum DriverStatus {
  available('available', 'Sẵn sàng'),
  driving('driving', 'Đang chạy'),
  offDuty('off_duty', 'Nghỉ phép');

  const DriverStatus(this.value, this.label);
  final String value;
  final String label;

  static DriverStatus fromValue(String value) {
    return DriverStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => DriverStatus.available,
    );
  }
}

class Driver {
  final int? id;
  final String fullName;
  final String phone;
  final String licenseNumber;
  final String licenseClass;
  final int? defaultVehicleId;
  final DriverStatus status;

  const Driver({
    this.id,
    required this.fullName,
    required this.phone,
    required this.licenseNumber,
    required this.licenseClass,
    this.defaultVehicleId,
    this.status = DriverStatus.available,
  });

  Driver copyWith({
    int? id,
    String? fullName,
    String? phone,
    String? licenseNumber,
    String? licenseClass,
    int? defaultVehicleId,
    bool clearDefaultVehicle = false,
    DriverStatus? status,
  }) {
    return Driver(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      licenseClass: licenseClass ?? this.licenseClass,
      defaultVehicleId: clearDefaultVehicle
          ? null
          : (defaultVehicleId ?? this.defaultVehicleId),
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'full_name': fullName,
      'phone': phone,
      'license_number': licenseNumber,
      'license_class': licenseClass,
      'default_vehicle_id': defaultVehicleId,
      'status': status.value,
    };
  }

  factory Driver.fromMap(Map<String, dynamic> map) {
    return Driver(
      id: map['id'] as int?,
      fullName: map['full_name'] as String,
      phone: map['phone'] as String,
      licenseNumber: map['license_number'] as String,
      licenseClass: map['license_class'] as String,
      defaultVehicleId: map['default_vehicle_id'] as int?,
      status: DriverStatus.fromValue(map['status'] as String),
    );
  }
}
