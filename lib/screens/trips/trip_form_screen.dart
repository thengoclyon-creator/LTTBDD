import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../models/waypoint.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../widgets/osm_route_map.dart';

class TripFormScreen extends StatefulWidget {
  const TripFormScreen({super.key});

  @override
  State<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends State<TripFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _fuelPriceCtrl = TextEditingController(
    text: AppConstants.defaultGasolinePriceVnd.toStringAsFixed(0),
  );

  int? _selectedVehicleId;
  int? _selectedDriverId;
  DateTime _scheduledAt = DateTime.now().add(const Duration(minutes: 30));

  List<Waypoint> _waypoints = [
    Waypoint(
      name: AppConstants.presetLocations[0]['name'] as String,
      latitude: AppConstants.presetLocations[0]['lat'] as double,
      longitude: AppConstants.presetLocations[0]['lng'] as double,
    ),
    Waypoint(
      name: AppConstants.presetLocations[2]['name'] as String,
      latitude: AppConstants.presetLocations[2]['lat'] as double,
      longitude: AppConstants.presetLocations[2]['lng'] as double,
    ),
  ];

  List<LatLng> _plannedPolyline = [];
  double _plannedDistanceKm = 0;
  double _estimatedDurationMin = 0;
  double _estimatedTollVnd = 0;
  double _estimatedFuelVnd = 0;
  bool _isCalculating = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<FleetProvider>();
      if (provider.vehicles.isNotEmpty) {
        final v = provider.vehicles.first;
        _selectedVehicleId = v.id;
        _fuelPriceCtrl.text =
            CostCalculatorService.defaultPriceForFuelType(v.fuelType)
                .toStringAsFixed(0);
      }
      if (provider.drivers.isNotEmpty) {
        _selectedDriverId = provider.drivers.first.id;
      }
      _recalculateRoute();
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _fuelPriceCtrl.dispose();
    super.dispose();
  }

  Future<void> _recalculateRoute({bool optimize = false}) async {
    if (_waypoints.length < 2) return;
    setState(() => _isCalculating = true);

    final provider = context.read<FleetProvider>();
    final vehicle = _selectedVehicleId != null
        ? provider.getVehicleById(_selectedVehicleId!)
        : null;

    if (optimize) {
      final opt = await provider.routingService.optimizeDeliveryRoute(
        waypoints: _waypoints,
        allTollStations: provider.tollStations,
      );
      _waypoints = opt.optimizedOrder;
      _plannedPolyline = opt.optimizedRoute.polyline;
      _plannedDistanceKm = opt.optimizedRoute.distanceKm;
      _estimatedDurationMin = opt.optimizedRoute.durationMinutes;
      _estimatedTollVnd = CostCalculatorService.calculateTotalTollFee(
        stations: opt.optimizedTolls,
        vehicleTollMultiplier: vehicle?.tollMultiplier ?? 1.0,
      );
      if (mounted && opt.savedDistanceKm > 0.1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Đã tối ưu thứ tự giao hàng: tiết kiệm ${AppFormatters.km(opt.savedDistanceKm)}',
            ),
          ),
        );
      }
    } else {
      final route = await provider.routingService.calculateOrderedRoute(
        _waypoints,
      );
      final tolls = provider.routingService.detectTollsAlongPolyline(
        route.polyline,
        provider.tollStations,
      );
      _plannedPolyline = route.polyline;
      _plannedDistanceKm = route.distanceKm;
      _estimatedDurationMin = route.durationMinutes;
      _estimatedTollVnd = CostCalculatorService.calculateTotalTollFee(
        stations: tolls,
        vehicleTollMultiplier: vehicle?.tollMultiplier ?? 1.0,
      );
    }

    _recalculateFuelOnly();
    if (mounted) setState(() => _isCalculating = false);
  }

  void _recalculateFuelOnly() {
    final provider = context.read<FleetProvider>();
    final vehicle = _selectedVehicleId != null
        ? provider.getVehicleById(_selectedVehicleId!)
        : null;
    final price = double.tryParse(_fuelPriceCtrl.text) ??
        AppConstants.defaultGasolinePriceVnd;

    _estimatedFuelVnd = CostCalculatorService.calculateFuelCost(
      distanceKm: _plannedDistanceKm,
      consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
      fuelPricePerLiter: price,
    ).fuelCostVnd;
  }

  Future<void> _pickScheduleDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _addWaypointFromPreset() async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text(
              'Chọn điểm giao hàng mẫu',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          ...AppConstants.presetLocations.map((loc) => ListTile(
                leading: const Icon(Icons.add_location_alt),
                title: Text(loc['name'] as String),
                subtitle: Text(
                  '${(loc['lat'] as double).toStringAsFixed(4)}, ${(loc['lng'] as double).toStringAsFixed(4)}',
                ),
                onTap: () => Navigator.pop(ctx, loc),
              )),
        ],
      ),
    );

    if (selected != null) {
      setState(() {
        _waypoints = [
          ..._waypoints,
          Waypoint(
            name: selected['name'] as String,
            latitude: selected['lat'] as double,
            longitude: selected['lng'] as double,
          ),
        ];
      });
      await _recalculateRoute();
    }
  }

  void _addWaypointByMapTap(LatLng latLng) {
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
    _recalculateRoute();
  }

  Future<void> _saveTrip() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVehicleId == null || _selectedDriverId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn xe và tài xế.')),
      );
      return;
    }
    if (_waypoints.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cần ít nhất 2 điểm (xuất phát & đến).')),
      );
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<FleetProvider>();
    final code = 'CH-${1000 + provider.trips.length + 1}';

    final trip = Trip(
      code: code,
      title: _titleCtrl.text.trim(),
      vehicleId: _selectedVehicleId!,
      driverId: _selectedDriverId!,
      scheduledAt: _scheduledAt,
      waypoints: _waypoints,
      plannedPolyline: _plannedPolyline,
      plannedDistanceKm: _plannedDistanceKm,
      estimatedDurationMin: _estimatedDurationMin,
      fuelPricePerLiter: double.tryParse(_fuelPriceCtrl.text) ?? 21500,
      estimatedFuelCostVnd: _estimatedFuelVnd,
      totalTollFeeVnd: _estimatedTollVnd,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
    );

    await provider.saveTrip(trip);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FleetProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lên lịch chuyến đi mới'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên / Mô tả chuyến hàng *',
                hintText: 'VD: Giao hàng tuyến Bình Dương - Biên Hòa',
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Nhập tên chuyến' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _selectedVehicleId,
                    decoration: const InputDecoration(labelText: 'Chọn xe *'),
                    items: provider.vehicles
                        .map((v) => DropdownMenuItem(
                              value: v.id,
                              child: Text('${v.plateNumber} (${v.name})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      setState(() {
                        _selectedVehicleId = v;
                        final vehicle =
                            v != null ? provider.getVehicleById(v) : null;
                        if (vehicle != null) {
                          _fuelPriceCtrl.text =
                              CostCalculatorService.defaultPriceForFuelType(
                            vehicle.fuelType,
                          ).toStringAsFixed(0);
                        }
                      });
                      _recalculateRoute();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _selectedDriverId,
                    decoration: const InputDecoration(labelText: 'Chọn tài xế *'),
                    items: provider.drivers
                        .map((d) => DropdownMenuItem(
                              value: d.id,
                              child: Text(d.fullName),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedDriverId = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _pickScheduleDateTime,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Thời gian khởi hành',
                        prefixIcon: Icon(Icons.calendar_today),
                      ),
                      child: Text(AppFormatters.dateTime(_scheduledAt)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _fuelPriceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Giá xăng/dầu (đ/L)',
                    ),
                    onChanged: (_) => setState(_recalculateFuelOnly),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Bản đồ chọn điểm & xem lộ trình
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Điểm dừng (chạm bản đồ để thêm)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: _addWaypointFromPreset,
                      icon: const Icon(Icons.add_location),
                      label: const Text('Điểm mẫu'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _isCalculating
                          ? null
                          : () => _recalculateRoute(optimize: true),
                      icon: const Icon(Icons.auto_fix_high),
                      label: const Text('Tối ưu'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: OsmRouteMap(
                  waypoints: _waypoints,
                  plannedPolyline: _plannedPolyline,
                  tollStations: provider.tollStations,
                  onMapTap: _addWaypointByMapTap,
                ),
              ),
            ),
            const SizedBox(height: 10),

            ..._waypoints.asMap().entries.map((entry) {
              final i = entry.key;
              final w = entry.value;
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor:
                        i == 0 ? AppTheme.secondaryColor : AppTheme.primaryColor,
                    child: Text(
                      i == 0 ? 'XP' : '${i + 1}',
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                  title: Text(w.name),
                  subtitle: Text(
                    '${w.latitude.toStringAsFixed(4)}, ${w.longitude.toStringAsFixed(4)}',
                  ),
                  trailing: _waypoints.length > 2
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            setState(() => _waypoints.removeAt(i));
                            _recalculateRoute();
                          },
                        )
                      : null,
                ),
              );
            }),

            const SizedBox(height: 12),
            Card(
              color: Colors.blue.shade50,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Dự toán chuyến đi',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (_isCalculating)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '• Quãng đường dự kiến: ${AppFormatters.km(_plannedDistanceKm)} (${AppFormatters.durationMinutes(_estimatedDurationMin)})\n'
                      '• Chi phí xăng/dầu dự kiến: ${AppFormatters.vnd(_estimatedFuelVnd)}\n'
                      '• Lộ phí qua trạm ước tính: ${AppFormatters.vnd(_estimatedTollVnd)}',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Ghi chú cho tài xế'),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isSaving ? null : _saveTrip,
              icon: const Icon(Icons.save),
              label: Text(_isSaving ? 'Đang lưu...' : 'Lưu lịch chuyến đi'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
