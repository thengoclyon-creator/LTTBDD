import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../widgets/fleet_header.dart';
import '../../widgets/osm_route_map.dart';
import '../../widgets/status_badge.dart';
import '../map/route_optimizer_screen.dart';

class ActiveTripScreen extends StatefulWidget {
  final int tripId;

  const ActiveTripScreen({super.key, required this.tripId});

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  List<LatLng> _savedRoadTrack = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initTripMap());
  }

  Future<void> _initTripMap() async {
    final provider = context.read<FleetProvider>();
    final idx = provider.trips.indexWhere((t) => t.id == widget.tripId);
    if (idx != -1) {
      await provider.ensureRealRoadPolyline(provider.trips[idx]);
    }
    await _loadTracks();
  }

  Future<void> _loadTracks() async {
    final snapped = await context
        .read<FleetProvider>()
        .getRoadSnappedTrackForTrip(widget.tripId);
    if (mounted) {
      setState(() => _savedRoadTrack = snapped);
    }
  }

  void _showGpsNoticeDialog(
    BuildContext context,
    FleetProvider provider,
    Trip trip,
    String err,
  ) {
    if (!err.contains('máy ảo') && !err.contains('ngoài Việt Nam')) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('GPS đang ở vị trí máy ảo'),
        content: Text(err),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              provider.startSimulatedTracking(trip);
            },
            child: const Text('Mô phỏng tại VN'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<FleetProvider>(
      builder: (context, provider, _) {
        final tripIndex =
            provider.trips.indexWhere((t) => t.id == widget.tripId);
        if (tripIndex == -1) {
          return Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  FleetHeader(
                    eyebrow: 'CHI TIẾT CHUYẾN ĐI',
                    title: 'Không tìm thấy',
                    onBack: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
          );
        }

        final trip = provider.trips[tripIndex];
        final vehicle = provider.getVehicleById(trip.vehicleId);
        final driver = provider.getDriverById(trip.driverId);
        final tollLogs = provider.getTollLogsForTrip(trip.id!);

        final isTrackingThisTrip = provider.trackingTripId == trip.id;
        final trackedLatLngs = isTrackingThisTrip
            ? provider.activeDisplayPolyline
            : _savedRoadTrack;
        final trackedCount = isTrackingThisTrip
            ? provider.activeTrackPoints.length
            : _savedRoadTrack.length;
        final devicePos = provider.currentDevicePosition;
        final safeDevicePos = (devicePos != null &&
                provider.isPositionReasonableForTrip(devicePos, trip))
            ? devicePos
            : null;
        final currentPos =
            (isTrackingThisTrip ? provider.activeDisplayHead : null) ??
                (trackedLatLngs.isNotEmpty
                    ? trackedLatLngs.last
                    : (safeDevicePos ??
                        (trip.waypoints.isNotEmpty
                            ? trip.waypoints.first.latLng
                            : null)));

        final distKm = trip.actualDistanceKm > 0
            ? trip.actualDistanceKm
            : trip.plannedDistanceKm;
        final fuelBreakdown = CostCalculatorService.calculateFuelCost(
          distanceKm: distKm,
          consumptionPer100Km: vehicle?.fuelConsumptionPer100Km ?? 9.0,
          fuelPricePerLiter: trip.fuelPricePerLiter,
        );

        final passedStationIds = tollLogs.map((e) => e.tollStationId).toSet();

        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                FleetHeader(
                  eyebrow: 'CHUYẾN #${trip.code}',
                  title: 'Bản đồ & Điều hành',
                  onBack: () => Navigator.pop(context),
                  trailing: (trip.status == TripStatus.scheduled ||
                          trip.status == TripStatus.inProgress)
                      ? IconButton(
                          tooltip: 'Hủy chuyến',
                          icon: const Icon(Icons.cancel_outlined,
                              color: AppTheme.textMuted),
                          onPressed: () async {
                            await provider.cancelTrip(trip);
                            if (context.mounted) Navigator.pop(context);
                          },
                        )
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Thanh trạng thái chuyến & xe/tài xế (giống Figma 05)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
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
                                    color: AppTheme.softGreenBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    isTrackingThisTrip
                                        ? '●  GPS trực tuyến'
                                        : '●  ${trip.status.label}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.softGreenText,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${vehicle?.plateNumber ?? '-'} · ${driver?.fullName ?? '-'}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              trip.title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Bản đồ OSM theo phong cách Figma 05
                      SizedBox(
                        height: 280,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: OsmRouteMap(
                            waypoints: trip.waypoints,
                            plannedPolyline: trip.plannedPolyline,
                            trackedPolyline: trackedLatLngs,
                            tollStations: provider.tollStations,
                            highlightedTollIds: passedStationIds,
                            currentPosition: currentPos,
                            activeVehiclePlate: vehicle?.plateNumber,
                            remoteVehicles: provider.remoteLiveVehicles
                                .where((rv) =>
                                    !(isTrackingThisTrip &&
                                        rv.tripCode == trip.code))
                                .toList(),
                            remoteTracks: Map<String, List<LatLng>>.from(
                              provider.remoteTracksByTrip,
                            )..removeWhere(
                                (code, _) =>
                                    isTrackingThisTrip && code == trip.code),
                            showZoomControls: true,
                            followCurrentPosition: isTrackingThisTrip,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Điều khiển điện thoại trên xe (GPS thật / Mô phỏng / Tối ưu / Hoàn thành)
                      if (trip.status == TripStatus.scheduled ||
                          trip.status == TripStatus.inProgress)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: AppTheme.forestDark,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'ĐIỆN THOẠI TRÊN XE · LƯU VẾT GPS',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.heroLabelText,
                                ),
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
                                          _showGpsNoticeDialog(
                                            context,
                                            provider,
                                            trip,
                                            err,
                                          );
                                        }
                                      },
                                      icon:
                                          const Icon(Icons.gps_fixed, size: 16),
                                      label: const Text('Theo dõi GPS thật'),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(
                                            color: AppTheme.forestMedium),
                                      ),
                                      onPressed: () =>
                                          provider.startSimulatedTracking(trip),
                                      icon: const Icon(Icons.play_arrow_rounded,
                                          size: 18),
                                      label: const Text('Mô phỏng xe chạy'),
                                    ),
                                  ] else ...[
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppTheme.amberBg,
                                        foregroundColor: AppTheme.amberText,
                                      ),
                                      onPressed: () async {
                                        await provider.stopTracking();
                                        await _loadTracks();
                                      },
                                      icon: const Icon(Icons.pause_rounded,
                                          size: 18),
                                      label: Text(
                                        'Tạm dừng ($trackedCount điểm)',
                                      ),
                                    ),
                                  ],
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(
                                          color: AppTheme.forestMedium),
                                    ),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => RouteOptimizerScreen(
                                              tripId: trip.id),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.alt_route_rounded,
                                        size: 16),
                                    label: const Text('Tối ưu lộ trình'),
                                  ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.softGreenBg,
                                      foregroundColor: AppTheme.softGreenText,
                                    ),
                                    onPressed: () async {
                                      await provider.completeTrip(trip);
                                      await _loadTracks();
                                    },
                                    icon: const Icon(Icons.check_circle_rounded,
                                        size: 16),
                                    label: const Text('Hoàn thành chuyến'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),

                      // Card Phát hiện qua trạm BOT (giống Figma 05)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Trạm thu phí BOT',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                if (trip.status != TripStatus.completed &&
                                    trip.status != TripStatus.cancelled)
                                  InkWell(
                                    onTap: () async {
                                      final station =
                                          await showModalBottomSheet(
                                        context: context,
                                        backgroundColor: Colors.white,
                                        builder: (ctx) => ListView(
                                          shrinkWrap: true,
                                          children: [
                                            const ListTile(
                                              title: Text(
                                                'Ghi nhận qua trạm thủ công',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w800),
                                              ),
                                            ),
                                            ...provider.tollStations.map(
                                              (s) => ListTile(
                                                leading: const Icon(Icons.toll,
                                                    color: AppTheme.amberText),
                                                title: Text(s.name),
                                                subtitle: Text(
                                                  'Phí xe này: ${AppFormatters.vnd(s.feeForMultiplier(vehicle?.tollMultiplier ?? 1.0))}',
                                                ),
                                                onTap: () =>
                                                    Navigator.pop(ctx, s),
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
                                    child: const Text(
                                      '+ Ghi nhận trạm',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textEyebrow,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (tollLogs.isEmpty)
                              const Text(
                                'Chưa ghi nhận lượt qua trạm nào.',
                                style: TextStyle(
                                    fontSize: 12, color: AppTheme.textMuted),
                              )
                            else
                              ...tollLogs.map((log) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        const StatusBadge(
                                          label: 'ĐÃ GHI NHẬN',
                                          backgroundColor: AppTheme.amberBg,
                                          color: AppTheme.amberText,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '${log.stationName} (${AppFormatters.time(log.passedAt)})',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          AppFormatters.vnd(log.feeVnd),
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Card Chi phí xăng & tổng tạm tính (đồng bộ màn hình 08)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: AppTheme.softGreenBg,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Chi phí nhiên liệu & vận hành',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                              label: 'Quãng đường dự kiến / thực tế',
                              value:
                                  '${AppFormatters.km(trip.plannedDistanceKm)} / ${AppFormatters.km(trip.actualDistanceKm)}',
                            ),
                            _InfoRow(
                              label: 'Nhiên liệu tiêu thụ',
                              value:
                                  '${AppFormatters.liters(fuelBreakdown.litersUsed)} × ${AppFormatters.vnd(trip.fuelPricePerLiter)}',
                            ),
                            _InfoRow(
                              label: 'Chi phí xăng/dầu',
                              value: AppFormatters.vnd(fuelBreakdown.fuelCostVnd),
                            ),
                            _InfoRow(
                              label: 'Lộ phí BOT',
                              value: AppFormatters.vnd(trip.totalTollFeeVnd),
                            ),
                            const Divider(height: 14),
                            _InfoRow(
                              label: 'Tổng chi phí chuyến',
                              value: AppFormatters.vnd(
                                  fuelBreakdown.fuelCostVnd +
                                      trip.totalTollFeeVnd),
                              bold: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _InfoRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 13 : 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: bold ? AppTheme.textPrimary : AppTheme.textMuted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 14 : 12,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
