import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/driver.dart';
import '../../models/toll_station.dart';
import '../../models/trip.dart';
import '../../models/vehicle.dart';
import '../../models/waypoint.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../services/routing_service.dart';
import '../../widgets/fleet_header.dart';
import '../../widgets/osm_route_map.dart';
import '../trips/active_trip_screen.dart';

class RouteOptimizerScreen extends StatefulWidget {
  final int? tripId;

  const RouteOptimizerScreen({super.key, this.tripId});

  @override
  State<RouteOptimizerScreen> createState() => _RouteOptimizerScreenState();
}

class _RouteOptimizerScreenState extends State<RouteOptimizerScreen> {
  final MapController _mapController = MapController();

  List<Waypoint> _waypoints = [
    Waypoint(
      name: AppConstants.presetLocations[0]['name'] as String,
      latitude: AppConstants.presetLocations[0]['lat'] as double,
      longitude: AppConstants.presetLocations[0]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[3]['name'] as String,
      latitude: AppConstants.presetLocations[3]['lat'] as double,
      longitude: AppConstants.presetLocations[3]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[1]['name'] as String,
      latitude: AppConstants.presetLocations[1]['lat'] as double,
      longitude: AppConstants.presetLocations[1]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[4]['name'] as String,
      latitude: AppConstants.presetLocations[4]['lat'] as double,
      longitude: AppConstants.presetLocations[4]['lng'] as double,
    ),
  ];

  int? _selectedVehicleId;
  RouteOptimizationResult? _result;
  bool _isOptimizing = false;
  bool _preferAlternative = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<FleetProvider>();
      if (widget.tripId != null) {
        final idx = provider.trips.indexWhere((t) => t.id == widget.tripId);
        if (idx != -1) {
          final trip = provider.trips[idx];
          _waypoints = List<Waypoint>.from(trip.waypoints);
          _selectedVehicleId = trip.vehicleId;
        }
      }
      if (_selectedVehicleId == null && provider.vehicles.isNotEmpty) {
        _selectedVehicleId = provider.vehicles
            .firstWhere(
              (v) => v.status == VehicleStatus.available,
              orElse: () => provider.vehicles.first,
            )
            .id;
      }
      _runOptimization();
    });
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

  Future<void> _applySelectedRoute() async {
    if (_result == null) return;
    final provider = context.read<FleetProvider>();
    final chosenOrder = _preferAlternative
        ? _result!.originalOrder
        : _result!.optimizedOrder;
    final chosenRoute = _preferAlternative
        ? _result!.originalRoute
        : _result!.optimizedRoute;
    final chosenTolls = _preferAlternative
        ? _result!.originalTolls
        : _result!.optimizedTolls;

    if (widget.tripId != null) {
      final idx = provider.trips.indexWhere((t) => t.id == widget.tripId);
      if (idx != -1) {
        await _applyToExistingTrip(
          provider,
          provider.trips[idx],
          chosenOrder,
          chosenRoute,
          chosenTolls,
        );
        return;
      }
    }

    if (!mounted) return;
    final editableTrips = provider.trips
        .where((t) =>
            t.status == TripStatus.scheduled ||
            t.status == TripStatus.inProgress)
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Áp dụng ${_preferAlternative ? "Tuyến B" : "Tuyến A"} (${AppFormatters.km(chosenRoute.distanceKm)})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Chọn chuyến để gán lộ trình này hoặc tạo chuyến mới rồi mở mô phỏng chạy ngay:',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _createNewTripAndOpen(
                      provider,
                      chosenOrder,
                      chosenRoute,
                      chosenTolls,
                    );
                  },
                  icon: const Icon(Icons.add_road_rounded),
                  label: const Text('Tạo chuyến mới theo lộ trình này'),
                ),
              ),
              if (editableTrips.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Hoặc ghi đè vào chuyến đang có:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                ...editableTrips.take(3).map(
                      (t) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.local_shipping_outlined,
                            color: AppTheme.forestDark),
                        title: Text('#${t.code} · ${t.title}',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(t.status.label),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await _applyToExistingTrip(
                            provider,
                            t,
                            chosenOrder,
                            chosenRoute,
                            chosenTolls,
                          );
                        },
                      ),
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _applyToExistingTrip(
    FleetProvider provider,
    Trip trip,
    List<Waypoint> chosenOrder,
    RouteCalculationResult chosenRoute,
    List<TollStation> chosenTolls,
  ) async {
    if (provider.isTripTracked(trip.id)) {
      await provider.stopTracking(trip.id);
    }
    if (trip.id != null) {
      await provider.clearTripTracks(trip.id!);
    }
    final vehicle = provider.getVehicleById(trip.vehicleId);
    final tollVnd = CostCalculatorService.calculateTotalTollFee(
      stations: chosenTolls,
      vehicleTollMultiplier: vehicle?.tollMultiplier ?? 1.0,
    );
    final fuelVnd = CostCalculatorService.calculateFuelCost(
      distanceKm: chosenRoute.distanceKm,
      consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
      fuelPricePerLiter: trip.fuelPricePerLiter,
    ).fuelCostVnd;

    final freshWaypoints =
        chosenOrder.map((w) => w.copyWith(isCompleted: false)).toList();

    await provider.saveTrip(
      trip.copyWith(
        waypoints: freshWaypoints,
        plannedPolyline: chosenRoute.polyline,
        plannedDistanceKm: chosenRoute.distanceKm,
        estimatedDurationMin: chosenRoute.durationMinutes,
        estimatedFuelCostVnd: fuelVnd,
        actualDistanceKm: 0,
        actualFuelCostVnd: 0,
        totalTollFeeVnd: tollVnd,
      ),
    );
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ActiveTripScreen(tripId: trip.id!),
      ),
    );
  }

  Future<void> _createNewTripAndOpen(
    FleetProvider provider,
    List<Waypoint> chosenOrder,
    RouteCalculationResult chosenRoute,
    List<TollStation> chosenTolls,
  ) async {
    if (provider.vehicles.isEmpty || provider.drivers.isEmpty) return;
    final vehicle = _selectedVehicleId != null
        ? (provider.getVehicleById(_selectedVehicleId!) ??
            provider.vehicles.first)
        : provider.vehicles.first;
    final driver = provider.drivers.firstWhere(
      (d) =>
          d.status == DriverStatus.available &&
          d.defaultVehicleId == vehicle.id,
      orElse: () => provider.drivers.firstWhere(
        (d) => d.status == DriverStatus.available,
        orElse: () => provider.drivers.first,
      ),
    );
    final fuelPrice =
        CostCalculatorService.defaultPriceForFuelType(vehicle.fuelType);
    final tollVnd = CostCalculatorService.calculateTotalTollFee(
      stations: chosenTolls,
      vehicleTollMultiplier: vehicle.tollMultiplier,
    );
    final fuelVnd = CostCalculatorService.calculateFuelCost(
      distanceKm: chosenRoute.distanceKm,
      consumptionPer100Km: vehicle.fuelConsumptionPer100Km,
      fuelPricePerLiter: fuelPrice,
    ).fuelCostVnd;

    final code = provider.generateNextTripCode();
    final freshWaypoints =
        chosenOrder.map((w) => w.copyWith(isCompleted: false)).toList();
    final newTrip = Trip(
      code: code,
      title:
          '${freshWaypoints.first.name.split(',').first} → ${freshWaypoints.last.name.split(',').first}',
      vehicleId: vehicle.id!,
      driverId: driver.id!,
      scheduledAt: DateTime.now(),
      waypoints: freshWaypoints,
      plannedPolyline: chosenRoute.polyline,
      plannedDistanceKm: chosenRoute.distanceKm,
      estimatedDurationMin: chosenRoute.durationMinutes,
      fuelPricePerLiter: fuelPrice,
      estimatedFuelCostVnd: fuelVnd,
      totalTollFeeVnd: tollVnd,
    );
    final newId = await provider.saveTrip(newTrip);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ActiveTripScreen(tripId: newId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FleetProvider>();
    Trip? linkedTrip;
    if (widget.tripId != null) {
      final idx = provider.trips.indexWhere((t) => t.id == widget.tripId);
      if (idx != -1) linkedTrip = provider.trips[idx];
    }

    final Vehicle? vehicle = _selectedVehicleId != null
        ? provider.getVehicleById(_selectedVehicleId!)
        : (provider.vehicles.isNotEmpty ? provider.vehicles.first : null);

    final optimizedOrder = _result?.optimizedOrder ?? _waypoints;
    final displayedOrder =
        _preferAlternative ? (_result?.originalOrder ?? _waypoints) : optimizedOrder;

    final primaryPolyline = _preferAlternative
        ? (_result?.originalRoute.polyline ?? const <LatLng>[])
        : (_result?.optimizedRoute.polyline ?? const <LatLng>[]);
    final secondaryPolyline = _preferAlternative
        ? (_result?.optimizedRoute.polyline ?? const <LatLng>[])
        : (_result?.originalRoute.polyline ?? const <LatLng>[]);

    final savedMin = _result?.savedDurationMinutes.round() ?? 0;
    final optDist = _result?.optimizedRoute.distanceKm ?? 0;
    final optMin = _result?.optimizedRoute.durationMinutes ?? 0;
    final optTollCount = _result?.optimizedTolls.length ?? 0;

    final altDist = _result?.originalRoute.distanceKm ?? 0;
    final altMin = _result?.originalRoute.durationMinutes ?? 0;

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

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            FleetHeader(
              eyebrow: linkedTrip != null
                  ? 'CHUYẾN #${linkedTrip.code}'
                  : 'GỢI Ý LỘ TRÌNH',
              title: 'Tối ưu lộ trình',
              onBack: () => Navigator.pop(context),
              trailing: _isOptimizing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : IconButton(
                      tooltip: 'Tính lại tối ưu',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: _runOptimization,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Bản đồ OSM kích thước 248px, bo góc 18px theo Figma 04
                  SizedBox(
                    height: 248,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: OsmRouteMap(
                        mapController: _mapController,
                        waypoints: displayedOrder,
                        plannedPolyline: primaryPolyline,
                        secondaryPolyline: secondaryPolyline,
                        tollStations: provider.tollStations,
                        highlightedTollIds: (_result?.optimizedTolls ?? [])
                            .where((s) => s.id != null)
                            .map((s) => s.id!)
                            .toSet(),
                        currentPosition: provider.currentDevicePosition,
                        onMapTap: _onMapTap,
                        initialZoom: 10.4,
                        showZoomControls: false,
                        topRightBadge: 'SƠ ĐỒ TUYẾN',
                        bottomLeftBadge: 'QL 1A',
                      ),
                    ),
                  ),
                  const SizedBox(height: 13),

                  // Card ĐỀ XUẤT tối ưu (#173B2C) giống Figma 04
                  GestureDetector(
                    onTap: () => setState(() => _preferAlternative = false),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.forestDark,
                        borderRadius: BorderRadius.circular(16),
                        border: !_preferAlternative
                            ? Border.all(color: AppTheme.limeAccent, width: 1.5)
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  color: AppTheme.limeAccent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'ĐỀ XUẤT',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                savedMin > 0
                                    ? '–$savedMin phút so với tuyến B'
                                    : 'Ngắn nhất theo OSRM/TSP',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFDAEDE0),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Tuyến A  ·  ${AppFormatters.durationMinutes(optMin)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${AppFormatters.km(optDist)}  ·  ${optimizedOrder.length} điểm  ·  $optTollCount trạm BOT'
                            '${savedFuelVnd > 0 ? "  ·  Tiết kiệm ${AppFormatters.compactVnd(savedFuelVnd)}" : ""}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFD7E8DC),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Card phương án thay thế (Tuyến B) giống Figma 04
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: () => setState(() => _preferAlternative = true),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(13),
                          border: _preferAlternative
                              ? Border.all(
                                  color: AppTheme.forestDark, width: 1.5)
                              : null,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Tuyến B  ·  Thứ tự gốc',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${AppFormatters.km(altDist)}  ·  ${AppFormatters.durationMinutes(altMin)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.neutralBg,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'THAY THẾ',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.neutralText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Thứ tự điểm dừng (01, 02, 03...) giống Figma 04
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thứ tự điểm dừng',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...displayedOrder.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final wp = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppTheme.softGreenBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    (idx + 1).toString().padLeft(2, '0'),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.softGreenText,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    wp.name,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Nút CTA màu #D9FB88
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: _applySelectedRoute,
                      child: Text(
                        _preferAlternative
                            ? 'Chọn tuyến B cho tài xế'
                            : 'Chọn tuyến A cho tài xế',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
