# FleetTrack VN - Ứng dụng Quản lý Đội xe & Giao hàng (Flutter)

Ứng dụng di động viết bằng **Dart & Flutter** dành cho doanh nghiệp vận tải nhỏ với `n` xe và `m` tài xế, mỗi xe trang bị điện thoại kết nối mạng.

## 7 Chức năng chính đã triển khai

1. **Quản lý các xe (`lib/screens/fleet/fleet_management_screen.dart`)**: Thêm/sửa/xóa xe, biển số, tải trọng, định mức nhiên liệu (L/100km), hệ số phí trạm, số ODO, mã điện thoại gắn trên xe, trạng thái.
2. **Quản lý tài xế (`lib/screens/fleet/fleet_management_screen.dart`)**: Thông tin tài xế, SĐT, số/hạng GPLX, xe phụ trách mặc định, trạng thái hoạt động.
3. **Quản lý chuyến đi & tài xế (`lib/screens/trips/trips_screen.dart`, `active_trip_screen.dart`)**: Phân công xe và tài xế, lọc theo trạng thái/tài xế, màn hình điện thoại trên xe theo dõi GPS thực tế (`geolocator`) hoặc **Mô phỏng xe chạy** để lưu vết tọa độ (`trip_tracks`) lên bản đồ OpenStreetMap.
4. **Quản lý & lên lịch chuyến đi (`lib/screens/trips/trip_form_screen.dart`)**: Tạo lịch chuyến đi, chọn nhiều điểm dừng từ danh sách mẫu hoặc chạm trực tiếp trên bản đồ OSM, tự động tính quãng đường, thời gian, phí trạm & tiền xăng dự toán.
5. **Gợi ý tài xế lộ trình tối ưu nhất (`lib/screens/map/route_optimizer_screen.dart`, `lib/services/routing_service.dart`)**:
   - Dùng **OSRM API** (`route/v1/driving` & `trip/v1/driving`) trên nền bản đồ **OpenStreetMap** (`flutter_map` + `latlong2`).
   - Kết hợp thuật toán **TSP (Nearest Neighbor + 2-opt)** nội bộ làm tầng fallback offline và so sánh trực quan đường gốc vs đường tối ưu (km, phút, tiền xăng tiết kiệm).
6. **Thống kê lộ phí của từng xe khi qua các trạm (`lib/screens/analytics/analytics_screen.dart`)**:
   - Quản lý danh mục trạm thu phí kèm tọa độ GPS.
   - Tự động phát hiện qua trạm theo bán kính GPS (geofence) khi xe chạy hoặc ghi nhận thủ công, tổng hợp lộ phí & số lượt qua trạm cho từng xe.
7. **Tính toán chi phí xăng cho các chuyến đi (`lib/services/cost_calculator_service.dart`, `analytics_screen.dart`)**:
   - Tính toán theo công thức `(Quãng đường × Định mức L/100km / 100) × Đơn giá nhiên liệu`, biểu đồ cột `fl_chart` so sánh chi phí xăng & phí trạm theo từng xe và công cụ tính nhanh.

## Packages sử dụng (`pub.dev`)

- `flutter_map` + `latlong2`: Bản đồ OpenStreetMap, vẽ marker và polyline lộ trình / lưu vết GPS.
- `geolocator`: Lấy vị trí GPS hiện tại và stream tọa độ theo thời gian thực.
- `sqflite` + `path`: Cơ sở dữ liệu SQLite cục bộ lưu xe, tài xế, trạm thu phí, chuyến đi, nhật ký trạm và vết GPS.
- `http`: Gọi OSRM Routing & Trip Optimization API.
- `fl_chart`: Biểu đồ cột thống kê chi phí xăng và lộ phí theo từng xe.
- `provider`, `intl`: Quản lý trạng thái và định dạng tiền tệ VNĐ / ngày giờ.

## Hướng dẫn khởi chạy trên máy có Flutter SDK

Vì thư mục dự án được tạo trực tiếp mã nguồn Flutter (`lib/`, `test/`, `pubspec.yaml`, quyền trong `AndroidManifest.xml` & `Info.plist`), khi chạy lần đầu trên máy đã cài Flutter SDK:

```bash
flutter create . --platforms=android,ios
flutter pub get
flutter test
flutter run
```

*(Lệnh `flutter create .` sẽ tự sinh đầy đủ các file Gradle/Runner wrapper còn lại của Android/iOS mà không ghi đè code trong `lib/`, `test/`, `pubspec.yaml`.)*
