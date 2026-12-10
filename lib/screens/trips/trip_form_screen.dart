import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/driver.dart';
import '../../models/trip.dart';
import '../../models/vehicle.dart';
import '../../models/waypoint.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../widgets/fleet_header.dart';
import '../map/route_optimizer_screen.dart';

class TripFormScreen extends StatefulWidget {
  const TripFormScreen({super.key});

  @override
  State<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends State<TripFormScreen> {
  final _notesCtrl = TextEditingController();
  final _fuelPriceCtrl = TextEditingController(
    text: AppConstants.defaultGasolinePriceVnd.toStringAsFixed(0),
  );

  int? _selectedVehicleId;
  int? _selectedDriverId;
  DateTime _scheduledAt = DateTime.now().add(const Duration(minutes: 30));
  bool _isSaving = false;

  List<Waypoint> _waypoints = [
    Waypoint(
      name: AppConstants.presetLocations[0]['name'] as String,
      latitude: AppConstants.presetLocations[0]['lat'] as double,
      longitude: AppConstants.presetLocations[0]['lng'] as double,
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<FleetProvider>();
      if (provider.vehicles.isNotEmpty) {
        final v = provider.vehicles.firstWhere(
          (item) => item.status == VehicleStatus.available,
          orElse: () => provider.vehicles.first,
        );
        setState(() {
          _selectedVehicleId = v.id;
          _fuelPriceCtrl.text =
              CostCalculatorService.defaultPriceForFuelType(v.fuelType)
                  .toStringAsFixed(0);
        });
      }
      if (provider.drivers.isNotEmpty) {
        final d = provider.drivers.firstWhere(
          (item) =>
              item.status == DriverStatus.available &&
              item.defaultVehicleId == _selectedVehicleId,
          orElse: () => provider.drivers.firstWhere(
            (item) => item.status == DriverStatus.available,
            orElse: () => provider.drivers.first,
          ),
        );
        setState(() => _selectedDriverId = d.id);
      }
    });
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _fuelPriceCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        _scheduledAt.year,
        _scheduledAt.month,
        _scheduledAt.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickLocation({int? replaceIndex}) async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          ListTile(
            title: Text(
              replaceIndex == null
                  ? 'Thêm điểm dừng giao hàng'
                  : 'Chọn địa điểm',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.my_location_rounded,
                size: 18,
                color: Color(0xFF0284C7),
              ),
            ),
            title: const Text(
              'Vị trí GPS hiện tại của tôi',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Lấy tọa độ thực tế từ điện thoại'),
            onTap: () async {
              final provider = context.read<FleetProvider>();
              final pos = await provider.refreshCurrentLocation();
              if (!ctx.mounted) return;
              if (pos != null) {
                Navigator.pop(ctx, {
                  'name': 'Vị trí hiện tại (GPS)',
                  'lat': pos.latitude,
                  'lng': pos.longitude,
                });
              } else {
                Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        provider.locationError ??
                            'Không lấy được GPS hiện tại.',
                      ),
                    ),
                  );
                }
              }
            },
          ),
          ...AppConstants.presetLocations.map((loc) => ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.softGreenBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: AppTheme.softGreenText,
                  ),
                ),
                title: Text(
                  loc['name'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${(loc['lat'] as double).toStringAsFixed(4)}, ${(loc['lng'] as double).toStringAsFixed(4)}',
                ),
                onTap: () => Navigator.pop(ctx, loc),
              )),
        ],
      ),
    );

    if (selected == null) return;
    final wp = Waypoint(
      name: selected['name'] as String,
      latitude: selected['lat'] as double,
      longitude: selected['lng'] as double,
    );
    setState(() {
      if (replaceIndex != null) {
        _waypoints[replaceIndex] = wp;
      } else {
        _waypoints = [..._waypoints, wp];
      }
    });
  }

  Future<void> _saveAndOpenOptimizer() async {
    if (_selectedVehicleId == null || _selectedDriverId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn xe và tài xế.')),
      );
      return;
    }
    if (_waypoints.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cần ít nhất 2 điểm dừng.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final provider = context.read<FleetProvider>();
      final vehicle = provider.getVehicleById(_selectedVehicleId!);
      final fuelPrice = double.tryParse(_fuelPriceCtrl.text) ??
          AppConstants.defaultGasolinePriceVnd;

      final route = await provider.routingService
          .calculateOrderedRoute(_waypoints)
          .timeout(
            const Duration(seconds: 5),
            onTimeout: () =>
                provider.routingService.offlineFallbackRoute(_waypoints),
          );
      final tolls = provider.routingService.detectTollsAlongPolyline(
        route.polyline,
        provider.tollStations,
      );
      final tollVnd = CostCalculatorService.calculateTotalTollFee(
        stations: tolls,
        vehicleTollMultiplier: vehicle?.tollMultiplier ?? 1.0,
      );
      final fuelVnd = CostCalculatorService.calculateFuelCost(
        distanceKm: route.distanceKm,
        consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
        fuelPricePerLiter: fuelPrice,
      ).fuelCostVnd;

      final code = provider.generateNextTripCode();
      final startShort = _waypoints.first.name.split(',').first;
      final endShort = _waypoints.last.name.split(',').first;

      final trip = Trip(
        code: code,
        title: '$startShort → $endShort',
        vehicleId: _selectedVehicleId!,
        driverId: _selectedDriverId!,
        scheduledAt: _scheduledAt,
        waypoints: _waypoints,
        plannedPolyline: route.polyline,
        plannedDistanceKm: route.distanceKm,
        estimatedDurationMin: route.durationMinutes,
        fuelPricePerLiter: fuelPrice,
        estimatedFuelCostVnd: fuelVnd,
        totalTollFeeVnd: tollVnd,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );

      final tripId = await provider.saveTrip(trip);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => RouteOptimizerScreen(tripId: tripId),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể lưu chuyến mới: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FleetProvider>();
    final nextCode = provider.generateNextTripCode();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            FleetHeader(
              eyebrow: 'CHUYẾN ĐI MỚI',
              title: 'Lên lịch chuyến',
              onBack: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Card 01 / Hành trình (giống Figma 03)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '01 / Hành trình',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._waypoints.asMap().entries.map((entry) {
                          final i = entry.key;
                          final w = entry.value;
                          final label = i == 0
                              ? 'Điểm xuất phát'
                              : (i == _waypoints.length - 1
                                  ? 'Điểm giao cuối'
                                  : 'Điểm giao $i');
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Material(
                                  color: AppTheme.background,
                                  borderRadius: BorderRadius.circular(9),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(9),
                                    onTap: () => _pickLocation(replaceIndex: i),
                                    child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.location_on_outlined,
                                            size: 16,
                                            color: AppTheme.textEyebrow,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              w.name,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w500,
                                                color: AppTheme.textPrimary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (_waypoints.length > 2)
                                            InkWell(
                                              onTap: () => setState(
                                                () => _waypoints.removeAt(i),
                                              ),
                                              child: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                                color: AppTheme.textMuted,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        InkWell(
                          onTap: () => _pickLocation(),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_rounded,
                                  size: 16,
                                  color: AppTheme.textEyebrow,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Thêm điểm dừng',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textEyebrow,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 13),

                  // Card 02 / Lịch & phân công (giống Figma 03)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '02 / Lịch & phân công',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _FieldPickerBox(
                                label: 'Ngày khởi hành',
                                icon: Icons.calendar_today_outlined,
                                value: AppFormatters.date(_scheduledAt),
                                onTap: _pickDate,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _FieldPickerBox(
                                label: 'Giờ',
                                icon: Icons.access_time_rounded,
                                value: AppFormatters.time(_scheduledAt),
                                onTap: _pickTime,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Xe đã chọn',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 5),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedVehicleId,
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(
                              Icons.local_shipping_outlined,
                              size: 17,
                              color: AppTheme.textEyebrow,
                            ),
                          ),
                          items: provider.vehicles
                              .map((v) => DropdownMenuItem(
                                    value: v.id,
                                    child: Text(
                                      '${v.plateNumber}  ·  ${v.vehicleType}',
                                      style: const TextStyle(fontSize: 12.5),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            setState(() {
                              _selectedVehicleId = v;
                              final vehicle = v != null
                                  ? provider.getVehicleById(v)
                                  : null;
                              if (vehicle != null) {
                                _fuelPriceCtrl.text =
                                    CostCalculatorService
                                        .defaultPriceForFuelType(
                                  vehicle.fuelType,
                                ).toStringAsFixed(0);
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Tài xế đã chọn',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 5),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedDriverId,
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(
                              Icons.person_outline_rounded,
                              size: 17,
                              color: AppTheme.textEyebrow,
                            ),
                          ),
                          items: provider.drivers
                              .map((d) => DropdownMenuItem(
                                    value: d.id,
                                    child: Text(
                                      '${d.fullName}  ·  ${d.status.label}',
                                      style: const TextStyle(fontSize: 12.5),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _selectedDriverId = v),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _fuelPriceCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontSize: 12.5),
                                decoration: const InputDecoration(
                                  labelText: 'Giá xăng/dầu (đ/L)',
                                  labelStyle: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _notesCtrl,
                                style: const TextStyle(fontSize: 12.5),
                                decoration: const InputDecoration(
                                  labelText: 'Ghi chú',
                                  labelStyle: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // CTA chính màu #D9FB88 theo Figma 03
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _isSaving ? null : _saveAndOpenOptimizer,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.textPrimary,
                              ),
                            )
                          : const Icon(Icons.alt_route_rounded, size: 19),
                      label: Text(
                        _isSaving
                            ? 'Đang tính lộ trình...'
                            : 'Lưu lịch & xem lộ trình',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Bản xem trước của chuyến #$nextCode',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textMuted,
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

class _FieldPickerBox extends StatelessWidget {
  final String label;
  final IconData icon;
  final String value;
  final VoidCallback onTap;

  const _FieldPickerBox({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.textMuted,
          ),
        ),
        const SizedBox(height: 5),
        Material(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: AppTheme.textEyebrow),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
