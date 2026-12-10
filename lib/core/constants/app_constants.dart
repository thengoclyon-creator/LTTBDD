import 'package:latlong2/latlong.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'FleetTrack VN';
  static const String osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String userAgentPackageName = 'com.example.fleet_delivery_app';
  static const String osrmBaseUrl = 'https://router.project-osrm.org';
  static const String osrmMirrorBaseUrl =
      'https://routing.openstreetmap.de/routed-car';
  static const String defaultApiBaseUrl = 'http://192.168.0.148:3000';
  static const double maxAcceptableGpsAccuracyMeters = 120.0;
  static const double maxDistanceFromRouteKm = 120.0;
  static const LatLng emulatorDefaultGps = LatLng(37.4219983, -122.084);

  // Giá nhiên liệu tham khảo mặc định (VNĐ/lít)
  static const double defaultGasolinePriceVnd = 21500;
  static const double defaultDieselPriceVnd = 19200;

  // Khoảng cách phát hiện trạm thu phí dọc tuyến (mét)
  static const double tollDetectionRadiusMeters = 450;

  // Tâm bản đồ mặc định (TP. Hồ Chí Minh)
  static const LatLng defaultMapCenter = LatLng(10.7769, 106.7009);

  // Danh sách địa điểm giao hàng mẫu phổ biến để chọn nhanh
  static const List<Map<String, dynamic>> presetLocations = [
    {'name': 'Kho Trung Tâm Q.1, TP.HCM', 'lat': 10.7769, 'lng': 106.7009},
    {'name': 'KCN Tân Bình, TP.HCM', 'lat': 10.8172, 'lng': 106.6345},
    {'name': 'KCN Sóng Thần, Bình Dương', 'lat': 10.8878, 'lng': 106.7524},
    {'name': 'TP. Biên Hòa, Đồng Nai', 'lat': 10.9574, 'lng': 106.8427},
    {'name': 'KCN Long Thành, Đồng Nai', 'lat': 10.7905, 'lng': 106.9532},
    {'name': 'Cảng Cát Lái, TP. Thủ Đức', 'lat': 10.7586, 'lng': 106.7931},
    {'name': 'KCN Hiệp Phước, Nhà Bè', 'lat': 10.6352, 'lng': 106.7485},
    {'name': 'TP. Tân An, Long An', 'lat': 10.5359, 'lng': 106.4137},
    {'name': 'TP. Mỹ Tho, Tiền Giang', 'lat': 10.3600, 'lng': 106.3600},
    {'name': 'TP. Vũng Tàu', 'lat': 10.3460, 'lng': 107.0843},
  ];
}
