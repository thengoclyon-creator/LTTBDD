import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/vehicle.dart';
import '../../models/waypoint.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../services/routing_service.dart';
import '../../widgets/osm_route_map.dart';

class RouteOptimizerScreen extends StatefulWidget {
  const RouteOptimizerScreen({super.key});

  @override
  State<RouteOptimizerScreen> createState() => _RouteOptimizerScreenState();
}

class _RouteOptimizerScreenState extends State<RouteOptimizerScreen> {
  final MapController _mapController = MapController();

  // Mặc định có 4 điểm chưa tối ưu (đi vòng) để demo ngay thuật toán tối ưu
  List<Waypoint> _waypoints = [
    Waypoint(
      name: AppConstants.presetLocations[0]['name'] as String,
      latitude: AppConstants.presetLocations[0]['lat'] as double,
      longitude: AppConstants.presetLocations[0]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[3]['name'] as String, // Biên Hòa
      latitude: AppConstants.presetLocations[3]['lat'] as double,
      longitude: AppConstants.presetLocations[3]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[1]['name'] as String, // KCN Tân Bình
      latitude: AppConstants.presetLocations[1]['lat'] as double,
      longitude: AppConstants.presetLocations[1]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[4]['name'] as String, // Long Thành
      latitude: AppConstants.presetLocations[4]['lat'] as double,
      longitude: AppConstants.presetLocations[4]['lng'] as double,
    ),
  ];

  int? _selectedVehicleId;
  RouteOptimizationResult? _result;
  bool _isOptimizing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<FleetProvider>();
      if (provider.vehicles.isNotEmpty) {
        _selectedVehicleId = provider.vehicles.first.id;
      }
      _runOptimization();
    });
  }

  Future<void> _useCurrentGpsAsStart() async {
    final provider = context.read<FleetProvider>();
    final pos = await provider.refreshCurrentLocation();
    if (!mounted) return;
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.locationError ?? 'Không lấy được vị trí GPS'),
        ),
      );
      return;
    }
    setState(() {
      _waypoints[0] = Waypoint(
        name: 'Vị trí GPS hiện tại',
        latitude: pos.latitude,
        longitude: pos.longitude,
      );
    });
    _mapController.move(pos, 11.5);
    await _runOptimization();
  }

  Future<void> _runOptimization() async {
    if (_waypoints.length < 2) return;
    setState(() => _isOptimizing = true);
    final provider = context.read<FleetProvider>();
    final res = await provider.routingService.optimizeDeliveryRoute(
      waypoints: _waypoints,
      allTollStations: provider.tollStations,
    );
    if (mounted) {
      setState(() {
        _result = res;
        _isOptimizing = false;
      });
    }
  }

  void _onMapTap(LatLng latLng) {
    setState(() {
      _waypoints = [
        ..._waypoints,
        Waypoint(
          name: 'Điểm giao #${_waypoints.length}',
          latitude: latLng.latitude,
          longitude: latLng.longitude,
        ),
      ];
    });
    _runOptimization();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FleetProvider>();
    final Vehicle? vehicle = _selectedVehicleId != null
        ? provider.getVehicleById(_selectedVehicleId!)
        : (provider.vehicles.isNotEmpty ? provider.vehicles.first : null);

    final displayedWaypoints = _result?.optimizedOrder ?? _waypoints;
    final optimizedPolyline = _result?.optimizedRoute.polyline ?? const [];
    final originalPolyline = _result?.originalRoute.polyline ?? const [];

    final fuelPrice = vehicle != null
        ? CostCalculatorService.defaultPriceForFuelType(vehicle.fuelType)
        : AppConstants.defaultGasolinePriceVnd;

    final savedFuelVnd = _result != null
        ? CostCalculatorService.calculateFuelCost(
            distanceKm: _result!.savedDistanceKm,
            consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
            fuelPricePerLiter: fuelPrice,
          ).fuelCostVnd
        : 0.0;

    final optimizedTollVnd = _result != null
        ? CostCalculatorService.calculateTotalTollFee(
            stations: _result!.optimizedTolls,
            vehicleTollMultiplier: vehicle?.tollMultiplier ?? 1.0,
          )
        : 0.0;

    final optimizedFuelVnd = _result != null
        ? CostCalculatorService.calculateFuelCost(
            distanceKm: _result!.optimizedRoute.distanceKm,
            consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
            fuelPricePerLiter: fuelPrice,
          ).fuelCostVnd
        : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gợi ý Lộ trình Tối ưu (OSM)'),
        actions: [
          IconButton(
            tooltip: 'Dùng GPS hiện tại làm điểm xuất phát',
            icon: const Icon(Icons.my_location),
            onPressed: _useCurrentGpsAsStart,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Chọn xe để tính định mức xăng & hệ số trạm chính xác
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: vehicle?.id,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Xe áp dụng tính chi phí',
                  ),
                  items: provider.vehicles
                      .map((v) => DropdownMenuItem(
                            value: v.id,
                            child: Text('${v.plateNumber} (${v.name})'),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedVehicleId = v),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _isOptimizing ? null : _runOptimization,
                icon: _isOptimizing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_fix_high),
                label: const Text('Tối ưu ngay'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Bản đồ OpenStreetMap hiển thị so sánh tuyến gốc vs tối ưu
          SizedBox(
            height: 290,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: OsmRouteMap(
                mapController: _mapController,
                waypoints: displayedWaypoints,
                plannedPolyline: optimizedPolyline,
                secondaryPolyline: originalPolyline,
                tollStations: provider.tollStations,
                highlightedTollIds: (_result?.optimizedTolls ?? [])
                    .where((s) => s.id != null)
                    .map((s) => s.id!)
                    .toSet(),
                currentPosition: provider.currentDevicePosition,
                onMapTap: _onMapTap,
                initialZoom: 10.2,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Chạm vào bản đồ để thêm điểm giao hàng mới. Đường liền xanh đậm: Lộ trình tối ưu • Đường đứt xám: Thứ tự gốc.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),

          // Thẻ kết quả so sánh tối ưu
          if (_result != null)
            Card(
              color: Colors.teal.shade50,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Kết quả phân tích lộ trình ngắn nhất',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Chip(
                          label: Text(
                            _result!.optimizedRoute.usedOnlineOsrm
                                ? 'OSRM Online'
                                : 'Offline TSP',
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _CompareBox(
                            title: 'Thứ tự ban đầu',
                            distance: AppFormatters.km(
                                _result!.originalRoute.distanceKm),
                            duration: AppFormatters.durationMinutes(
                                _result!.originalRoute.durationMinutes),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CompareBox(
                            title: 'Lộ trình tối ưu',
                            distance: AppFormatters.km(
                                _result!.optimizedRoute.distanceKm),
                            duration: AppFormatters.durationMinutes(
                                _result!.optimizedRoute.durationMinutes),
                            highlight: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '• Tiết kiệm: ${AppFormatters.km(_result!.savedDistanceKm)} '
                      '(${AppFormatters.durationMinutes(_result!.savedDurationMinutes)}) ≈ ${AppFormatters.vnd(savedFuelVnd)} tiền nhiên liệu\n'
                      '• Dự toán lộ trình tối ưu: Xăng ${AppFormatters.vnd(optimizedFuelVnd)} + '
                      'Phí trạm (${_result!.optimizedTolls.length} trạm) ${AppFormatters.vnd(optimizedTollVnd)}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),
          // Danh sách thứ tự gợi ý cho tài xế
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Thứ tự điểm giao gợi ý',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    if (_waypoints.length > 2) {
                      _waypoints = _waypoints.sublist(0, 2);
                      _runOptimization();
                    }
                  });
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Thu gọn'),
              ),
            ],
          ),
          ...displayedWaypoints.asMap().entries.map((entry) {
            final idx = entry.key;
            final wp = entry.value;
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: idx == 0
                      ? AppTheme.secondaryColor
                      : AppTheme.primaryColor,
                  child: Text(
                    idx == 0 ? 'XP' : '${idx + 1}',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
                title: Text(wp.name),
                subtitle: Text(
                  '${wp.latitude.toStringAsFixed(4)}, ${wp.longitude.toStringAsFixed(4)}',
                ),
                trailing: idx > 0 && _waypoints.length > 2
                    ? IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () {
                          setState(() {
                            _waypoints.removeWhere((w) =>
                                w.latitude == wp.latitude &&
                                w.longitude == wp.longitude &&
                                w.name == wp.name);
                          });
                          _runOptimization();
                        },
                      )
                    : null,
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _CompareBox extends StatelessWidget {
  final String title;
  final String distance;
  final String duration;
  final bool highlight;

  const _CompareBox({
    required this.title,
    required this.distance,
    required this.duration,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: highlight ? Colors.white : Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? AppTheme.secondaryColor : Colors.grey.shade300,
          width: highlight ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: highlight ? AppTheme.secondaryColor : Colors.grey.shade700,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            distance,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          Text(duration, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ],
      ),
    );
  }
}
