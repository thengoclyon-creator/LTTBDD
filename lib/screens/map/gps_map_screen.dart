import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fleet_header.dart';
import '../../widgets/osm_route_map.dart';
import '../../widgets/status_badge.dart';
import 'route_optimizer_screen.dart';

class GpsMapScreen extends StatefulWidget {
  final int? focusedTripId;

  const GpsMapScreen({super.key, this.focusedTripId});

  @override
  State<GpsMapScreen> createState() => _GpsMapScreenState();
}

class _GpsMapScreenState extends State<GpsMapScreen> {
  final MapController _mapController = MapController();
  int? _selectedTripId;
  int? _hydratedTripId;
  List<LatLng> _savedRoadTrack = [];

  @override
  void initState() {
    super.initState();
    _selectedTripId = widget.focusedTripId;
  }

  @override
  void didUpdateWidget(covariant GpsMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusedTripId != null &&
        widget.focusedTripId != oldWidget.focusedTripId) {
      _selectedTripId = widget.focusedTripId;
      _hydratedTripId = null;
    }
  }

  void _scheduleHydrationIfNeeded(FleetProvider provider, Trip trip) {
    if (trip.id == null || _hydratedTripId == trip.id) return;
    _hydratedTripId = trip.id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await provider.ensureRealRoadPolyline(trip);
      final snapped = await provider.getRoadSnappedTrackForTrip(trip.id!);
      if (mounted && _hydratedTripId == trip.id) {
        setState(() => _savedRoadTrack = snapped);
      }
    });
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

  void _showServerConfigDialog(BuildContext context, FleetProvider provider) {
    final ctrl = TextEditingController(text: provider.serverUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Địa chỉ Server MySQL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhập IP máy tính chạy Node.js (cùng Wi-Fi) hoặc link tunnel (4G):',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                hintText: 'http://192.168.1.174:3000',
                labelText: 'Server URL',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () async {
              final ok = await provider.setServerUrl(ctrl.text);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    ok
                        ? 'Đã kết nối MySQL (${provider.serverUrl})'
                        : 'Không kết nối được tới ${ctrl.text.trim()}',
                  ),
                ),
              );
            },
            child: const Text('Kiểm tra & Lưu'),
          ),
        ],
      ),
    );
  }

  Trip? _resolveTrip(FleetProvider provider) {
    if (provider.trips.isEmpty) return null;
    if (_selectedTripId != null) {
      final idx = provider.trips.indexWhere((t) => t.id == _selectedTripId);
      if (idx != -1) return provider.trips[idx];
    }
    if (provider.trackingTripId != null) {
      final idx =
          provider.trips.indexWhere((t) => t.id == provider.trackingTripId);
      if (idx != -1) return provider.trips[idx];
    }
    final activeIdx =
        provider.trips.indexWhere((t) => t.status == TripStatus.inProgress);
    if (activeIdx != -1) return provider.trips[activeIdx];
    final schedIdx =
        provider.trips.indexWhere((t) => t.status == TripStatus.scheduled);
    if (schedIdx != -1) return provider.trips[schedIdx];
    return provider.trips.first;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<FleetProvider>(
          builder: (context, provider, _) {
            final trip = _resolveTrip(provider);
            if (trip == null) {
              return const Center(
                child: Text('Chưa có chuyến đi để hiển thị bản đồ GPS.'),
              );
            }

            _scheduleHydrationIfNeeded(provider, trip);

            final vehicle = provider.getVehicleById(trip.vehicleId);
            final tollLogs = provider.getTollLogsForTrip(trip.id!);
            final isTrackingThis = provider.isTripTracked(trip.id);
            final activePts = provider.trackPointsForActiveTrip(trip.id);
            final trackedLatLngs = isTrackingThis
                ? provider.displayPolylineForTrip(trip.id)
                : _savedRoadTrack;
            final trackedCount =
                isTrackingThis ? activePts.length : _savedRoadTrack.length;
            final devicePos = provider.currentDevicePosition;
            final safeDevicePos = (devicePos != null &&
                    provider.isPositionReasonableForTrip(devicePos, trip))
                ? devicePos
                : null;
            final currentPos = trackedLatLngs.isNotEmpty
                ? trackedLatLngs.last
                : (safeDevicePos ??
                    (trip.waypoints.isNotEmpty
                        ? trip.waypoints.first.latLng
                        : null));

            final passedStationIds =
                tollLogs.map((e) => e.tollStationId).toSet();
            final latestLog = tollLogs.isNotEmpty ? tollLogs.first : null;
            final otherRemoteVehicles = provider.remoteLiveVehicles
                .where((rv) => !(isTrackingThis && rv.tripCode == trip.code))
                .toList();
            final otherRemoteTracks = Map<String, List<LatLng>>.from(
              provider.remoteTracksByTrip,
            )..removeWhere((code, _) => isTrackingThis && code == trip.code);

            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                FleetHeader(
                  eyebrow: 'THEO DÕI ĐỘI XE',
                  title: 'Bản đồ GPS',
                  trailing: provider.trips.length > 1
                      ? PopupMenuButton<int>(
                          tooltip: 'Đổi chuyến đang xem',
                          onSelected: (id) => setState(() {
                            _selectedTripId = id;
                            _hydratedTripId = null;
                            _savedRoadTrack = [];
                          }),
                          itemBuilder: (_) => provider.trips
                              .map((t) => PopupMenuItem(
                                    value: t.id,
                                    child: Text('#${t.code} · ${t.title}'),
                                  ))
                              .toList(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '#${trip.code}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const Icon(Icons.keyboard_arrow_down_rounded,
                                    size: 16),
                              ],
                            ),
                          ),
                        )
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Thanh trạng thái chuyến & kết nối (giống Figma 05)
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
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
                                isTrackingThis
                                    ? (provider.isTripSimulating(trip.id)
                                        ? '●  Đang mô phỏng GPS'
                                        : '●  GPS trực tuyến')
                                    : '●  ${trip.status.label}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.softGreenText,
                                ),
                              ),
                            ),
                            Text(
                              '#${trip.code}  ·  ${AppFormatters.time(DateTime.now())}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Khung bản đồ OSM cao 314px theo Figma 05
                      SizedBox(
                        height: 314,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: OsmRouteMap(
                            mapController: _mapController,
                            waypoints: trip.waypoints,
                            plannedPolyline: trip.plannedPolyline,
                            trackedPolyline: trackedLatLngs,
                            tollStations: provider.tollStations,
                            highlightedTollIds: passedStationIds,
                            currentPosition: currentPos,
                            activeVehiclePlate: vehicle?.plateNumber,
                            remoteVehicles: otherRemoteVehicles,
                            remoteTracks: otherRemoteTracks,
                            initialZoom: 11.0,
                            showZoomControls: true,
                            followCurrentPosition: isTrackingThis,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Thanh điều khiển GPS & Mô phỏng nhanh cho tài xế
                      if (trip.status == TripStatus.scheduled ||
                          trip.status == TripStatus.inProgress)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              if (!isTrackingThis) ...[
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
                                  icon: const Icon(Icons.gps_fixed, size: 16),
                                  label: const Text('GPS thật'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      provider.startSimulatedTracking(trip),
                                  icon: const Icon(Icons.play_arrow_rounded,
                                      size: 18),
                                  label: const Text('Mô phỏng chạy'),
                                ),
                              ] else ...[
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      provider.stopTracking(trip.id),
                                  icon:
                                      const Icon(Icons.pause_rounded, size: 18),
                                  label: Text(
                                    'Dừng ($trackedCount điểm)',
                                  ),
                                ),
                              ],
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => RouteOptimizerScreen(
                                        tripId: trip.id,
                                      ),
                                    ),
                                  );
                                  if (mounted) {
                                    setState(() {
                                      _hydratedTripId = null;
                                      _savedRoadTrack = [];
                                    });
                                  }
                                },
                                icon: const Icon(Icons.alt_route_rounded,
                                    size: 17),
                                label: const Text('Tối ưu'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => provider.completeTrip(trip),
                                icon: const Icon(Icons.check_circle_outline,
                                    size: 17),
                                label: const Text('Hoàn thành'),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),

                      // Card Xe trực tuyến qua MySQL (xem vị trí điện thoại thật / máy khác)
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
                                const Expanded(
                                  child: Text(
                                    'Đội xe trực tuyến (MySQL)',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                                StatusBadge(
                                  label: provider.isServerConnected
                                      ? 'ONLINE (${provider.remoteLiveVehicles.length})'
                                      : 'NGOẠI TUYẾN',
                                  backgroundColor: provider.isServerConnected
                                      ? AppTheme.softGreenBg
                                      : AppTheme.neutralBg,
                                  color: provider.isServerConnected
                                      ? AppTheme.softGreenText
                                      : AppTheme.neutralText,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Server: ${provider.serverUrl}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textMuted,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (provider.remoteLiveVehicles.isNotEmpty)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                    ),
                                    onPressed: () {
                                      final pts = <LatLng>[
                                        if (currentPos != null) currentPos,
                                        ...provider.remoteLiveVehicles
                                            .map((rv) => rv.position),
                                      ];
                                      if (pts.length >= 2) {
                                        _mapController.fitCamera(
                                          CameraFit.coordinates(
                                            coordinates: pts,
                                            padding: const EdgeInsets.all(42),
                                            maxZoom: 14.0,
                                          ),
                                        );
                                      } else if (pts.length == 1) {
                                        _mapController.move(pts.first, 13.5);
                                      }
                                    },
                                    icon: const Icon(Icons.fit_screen_rounded,
                                        size: 15),
                                    label: const Text('Hiện hết'),
                                  ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                  ),
                                  onPressed: () => _showServerConfigDialog(
                                      context, provider),
                                  icon: const Icon(Icons.settings_outlined,
                                      size: 15),
                                  label: const Text('Đổi IP'),
                                ),
                              ],
                            ),
                            if (provider.remoteLiveVehicles.isEmpty)
                              const Text(
                                'Chưa có xe khác phát GPS lên MySQL. Trên máy kia, chọn chuyến khác rồi bấm "GPS thật".',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppTheme.textMuted,
                                ),
                              )
                            else
                              ...provider.remoteLiveVehicles.map(
                                (rv) => InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () =>
                                      _mapController.move(rv.position, 14.5),
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE0F2FE),
                                            borderRadius:
                                                BorderRadius.circular(9),
                                          ),
                                          child: const Icon(
                                            Icons.local_shipping_rounded,
                                            size: 16,
                                            color: Color(0xFF0369A1),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${rv.vehiclePlate} · #${rv.tripCode} (${rv.status == 'in_progress' ? 'Đang chạy' : (rv.status == 'completed' ? 'Hoàn thành' : 'Tạm dừng')})',
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.textPrimary,
                                                ),
                                              ),
                                              Text(
                                                '${rv.driverName.isNotEmpty ? rv.driverName : 'Tài xế'} · ${rv.speedKmh.toStringAsFixed(0)} km/h · ${AppFormatters.km(rv.actualDistanceKm)}',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppTheme.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Icon(
                                          Icons.my_location_rounded,
                                          size: 16,
                                          color: Color(0xFF0284C7),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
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
                                const Expanded(
                                  child: Text(
                                    'Phát hiện qua trạm BOT',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                                StatusBadge(
                                  label: latestLog != null
                                      ? 'ĐÃ GHI NHẬN'
                                      : 'CHƯA QUA TRẠM',
                                  backgroundColor: latestLog != null
                                      ? AppTheme.amberBg
                                      : AppTheme.neutralBg,
                                  color: latestLog != null
                                      ? AppTheme.amberText
                                      : AppTheme.neutralText,
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              latestLog != null
                                  ? '${AppFormatters.time(latestLog.passedAt)}  ·  ${latestLog.stationName}'
                                  : 'Tự động phát hiện khi xe vào vùng bán kính 450 m',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Lộ phí ghi nhận',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  AppFormatters.vnd(trip.totalTollFeeVnd),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Card Nhật ký lưu vết GPS (giống Figma 05)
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
                                  'Nhật ký GPS',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${trip.waypoints.length} mốc hành trình',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textEyebrow,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ...trip.waypoints.take(3).map((wp) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          wp.isCompleted
                                              ? 'Đã qua ${wp.name.split(',').first}'
                                              : 'Điểm đến: ${wp.name.split(',').first}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: AppTheme.textMuted,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        wp.isCompleted
                                            ? 'Hoàn tất'
                                            : AppFormatters.time(
                                                trip.scheduledAt),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Quãng đường thực tế lưu vết',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                                Text(
                                  AppFormatters.km(trip.actualDistanceKm > 0
                                      ? trip.actualDistanceKm
                                      : trip.plannedDistanceKm),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Banner chế độ mất mạng (giống Figma 05)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppTheme.softGreenBg,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Row(
                          children: [
                            Text(
                              'Mất mạng? ',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.softGreenText,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Hiển thị vị trí GPS lưu gần nhất trong SQLite.',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF3C5548),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
