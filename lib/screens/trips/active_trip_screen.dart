import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../models/trip_track_point.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../widgets/osm_route_map.dart';
import '../../widgets/status_badge.dart';

class ActiveTripScreen extends StatefulWidget {
  final int tripId;

  const ActiveTripScreen({super.key, required this.tripId});

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  List<TripTrackPoint> _savedTracks = [];

  @override
  void initState() {
    super.initState();
    _loadTracks();
  }

  Future<void> _loadTracks() async {
    final tracks =
        await context.read<FleetProvider>().getTrackPointsForTrip(widget.tripId);
    if (mounted) {
      setState(() => _savedTracks = tracks);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<FleetProvider>(
      builder: (context, provider, _) {
        final tripIndex =
            provider.trips.indexWhere((t) => t.id == widget.tripId);
        if (tripIndex == -1) {
          return Scaffold(
            appBar: AppBar(title: const Text('Chi tiết chuyến đi')),
            body: const Center(child: Text('Không tìm thấy chuyến đi')),
          );
        }

        final trip = provider.trips[tripIndex];
        final vehicle = provider.getVehicleById(trip.vehicleId);
        final driver = provider.getDriverById(trip.driverId);
        final tollLogs = provider.getTollLogsForTrip(trip.id!);

        final isTrackingThisTrip = provider.trackingTripId == trip.id;
        final trackPoints = isTrackingThisTrip
            ? provider.activeTrackPoints
            : _savedTracks;
        final trackedLatLngs = trackPoints.map((e) => e.latLng).toList();
        final currentPos = trackedLatLngs.isNotEmpty
            ? trackedLatLngs.last
            : provider.currentDevicePosition;

        final distKm = trip.actualDistanceKm > 0
            ? trip.actualDistanceKm
            : trip.plannedDistanceKm;
        final fuelBreakdown = CostCalculatorService.calculateFuelCost(
          distanceKm: distKm,
          consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
          fuelPricePerLiter: trip.fuelPricePerLiter,
        );

        final passedStationIds =
            tollLogs.map((e) => e.tollStationId).toSet();

        return Scaffold(
          appBar: AppBar(
            title: Text('${trip.code} • Điều hành & Lưu vết'),
            actions: [
              if (trip.status == TripStatus.scheduled ||
                  trip.status == TripStatus.inProgress)
                IconButton(
                  tooltip: 'Hủy chuyến',
                  icon: const Icon(Icons.cancel_outlined),
                  onPressed: () async {
                    await provider.cancelTrip(trip);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Thông tin xe & tài xế
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              trip.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          StatusBadge(
                            label: trip.status.label,
                            color: trip.status == TripStatus.inProgress
                                ? Colors.green.shade700
                                : AppTheme.primaryColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Xe: ${vehicle?.plateNumber ?? '-'} (${vehicle?.name ?? '-'}) • Định mức ${vehicle?.fuelConsumptionPer100Km ?? 0} L/100km\n'
                        'Tài xế: ${driver?.fullName ?? '-'} (${driver?.phone ?? '-'})\n'
                        'Lịch: ${AppFormatters.dateTime(trip.scheduledAt)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Bản đồ OSM theo dõi vị trí & lưu vết GPS
              SizedBox(
                height: 280,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: OsmRouteMap(
                    waypoints: trip.waypoints,
                    plannedPolyline: trip.plannedPolyline,
                    trackedPolyline: trackedLatLngs,
                    tollStations: provider.tollStations,
                    highlightedTollIds: passedStationIds,
                    currentPosition: currentPos,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _LegendDot(
                    color: AppTheme.primaryColor,
                    label: 'Lộ trình dự kiến',
                  ),
                  const SizedBox(width: 14),
                  const _LegendDot(
                    color: Color(0xFF16A34A),
                    label: 'Vết GPS thực tế',
                  ),
                  const SizedBox(width: 14),
                  _LegendDot(
                    color: Colors.orange.shade700,
                    label: 'Trạm đã qua',
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Điều khiển GPS thực tế / Mô phỏng cho điện thoại trên xe
              if (trip.status == TripStatus.scheduled ||
                  trip.status == TripStatus.inProgress)
                Card(
                  color: Colors.blue.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Chế độ Điện thoại trên xe (Lưu vết GPS & Trạm)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!isTrackingThisTrip) ...[
                              FilledButton.icon(
                                onPressed: () async {
                                  final err = await provider
                                      .startRealGpsTracking(trip);
                                  if (err != null && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err)),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.gps_fixed),
                                label: const Text('Theo dõi GPS thật'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await provider.startSimulatedTracking(trip);
                                },
                                icon: const Icon(Icons.play_arrow),
                                label: const Text('Mô phỏng xe chạy'),
                              ),
                            ] else ...[
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.orange.shade700,
                                ),
                                onPressed: () async {
                                  await provider.stopTracking();
                                  await _loadTracks();
                                },
                                icon: const Icon(Icons.pause),
                                label: Text(
                                  provider.isSimulating
                                      ? 'Dừng mô phỏng (${trackPoints.length} điểm)'
                                      : 'Tạm dừng GPS (${trackPoints.length} điểm)',
                                ),
                              ),
                            ],
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.green.shade700,
                              ),
                              onPressed: () async {
                                await provider.completeTrip(trip);
                                await _loadTracks();
                              },
                              icon: const Icon(Icons.check_circle),
                              label: const Text('Hoàn thành chuyến'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 12),

              // Chi phí nhiên liệu & lộ phí
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chi phí xăng & Lộ phí chuyến đi',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      _CostRow(
                        label: 'Quãng đường dự kiến / thực tế',
                        value:
                            '${AppFormatters.km(trip.plannedDistanceKm)} / ${AppFormatters.km(trip.actualDistanceKm)}',
                      ),
                      _CostRow(
                        label: 'Nhiên liệu tiêu thụ ước tính',
                        value:
                            '${AppFormatters.liters(fuelBreakdown.litersUsed)} × ${AppFormatters.vnd(trip.fuelPricePerLiter)}',
                      ),
                      _CostRow(
                        label: 'Chi phí xăng/dầu',
                        value: AppFormatters.vnd(fuelBreakdown.fuelCostVnd),
                      ),
                      _CostRow(
                        label: 'Tổng lộ phí qua trạm (${tollLogs.length} trạm)',
                        value: AppFormatters.vnd(trip.totalTollFeeVnd),
                      ),
                      const Divider(),
                      _CostRow(
                        label: 'Tổng chi phí vận hành',
                        value: AppFormatters.vnd(
                            fuelBreakdown.fuelCostVnd + trip.totalTollFeeVnd),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Nhật ký qua trạm thu phí + nút ghi nhận thủ công
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Trạm thu phí đã qua',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          if (trip.status != TripStatus.completed &&
                              trip.status != TripStatus.cancelled)
                            TextButton.icon(
                              onPressed: () async {
                                final station = await showModalBottomSheet(
                                  context: context,
                                  builder: (ctx) => ListView(
                                    shrinkWrap: true,
                                    children: [
                                      const ListTile(
                                        title: Text(
                                          'Ghi nhận qua trạm thủ công',
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      ...provider.tollStations.map(
                                        (s) => ListTile(
                                          leading: const Icon(Icons.toll),
                                          title: Text(s.name),
                                          subtitle: Text(
                                            'Phí xe này: ${AppFormatters.vnd(s.feeForMultiplier(vehicle?.tollMultiplier ?? 1.0))}',
                                          ),
                                          onTap: () => Navigator.pop(ctx, s),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                if (station != null) {
                                  await provider.recordManualTollPass(
                                      trip, station);
                                }
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('Ghi nhận trạm'),
                            ),
                        ],
                      ),
                      if (tollLogs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Chưa ghi nhận lượt qua trạm nào.',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        )
                      else
                        ...tollLogs.map((log) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.toll,
                                  color: Colors.deepOrange),
                              title: Text(log.stationName),
                              subtitle: Text(
                                '${AppFormatters.dateTime(log.passedAt)} • ${log.autoDetected ? 'Tự động GPS' : 'Thủ công'}',
                              ),
                              trailing: Text(
                                AppFormatters.vnd(log.feeVnd),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                            )),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Danh sách điểm giao
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Lộ trình các điểm giao hàng',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      ...trip.waypoints.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final w = entry.value;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            w.isCompleted
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: w.isCompleted
                                ? Colors.green.shade700
                                : Colors.grey,
                          ),
                          title: Text('${idx + 1}. ${w.name}'),
                          subtitle: Text(
                            '${w.latitude.toStringAsFixed(4)}, ${w.longitude.toStringAsFixed(4)}',
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CostRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _CostRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: bold ? 14.5 : 13.5,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              fontSize: bold ? 15 : 13.5,
              color: bold ? AppTheme.primaryColor : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
