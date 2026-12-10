import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../models/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fleet_header.dart';
import '../../widgets/status_badge.dart';
import '../trips/active_trip_screen.dart';
import '../trips/trip_form_screen.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onNavigateTab;
  final ValueChanged<int>? onOpenTripMap;

  const DashboardScreen({
    super.key,
    required this.onNavigateTab,
    this.onOpenTripMap,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DateTime _lastSyncedAt = DateTime.now();

  Future<void> _syncGps(FleetProvider provider) async {
    final pos = await provider.refreshCurrentLocation();
    if (!mounted) return;
    setState(() => _lastSyncedAt = DateTime.now());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pos != null
              ? 'Đã đồng bộ GPS: ${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}'
              : (provider.locationError ?? 'Đã đồng bộ dữ liệu nội bộ'),
        ),
      ),
    );
  }

  void _showNotifications(BuildContext context, FleetProvider provider) {
    final recentLogs = provider.tollLogs.take(5).toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Thông báo điều phối & trạm BOT',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            if (recentLogs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Chưa có lượt qua trạm BOT mới.'),
              )
            else
              ...recentLogs.map((log) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.amberBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.toll,
                          color: AppTheme.amberText, size: 18),
                    ),
                    title: Text(
                      log.stationName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${AppFormatters.dateTime(log.passedAt)} · ${log.autoDetected ? 'Tự động GPS' : 'Thủ công'}',
                    ),
                    trailing: Text(
                      AppFormatters.vnd(log.feeVnd),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<FleetProvider>(
          builder: (context, provider, _) {
            if (provider.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            final activeTrips = provider.trips
                .where((t) => t.status == TripStatus.inProgress)
                .toList();
            final scheduledTrips = provider.trips
                .where((t) => t.status == TripStatus.scheduled)
                .toList();
            final totalVehicles = provider.vehicles.length;
            final readyOrRunningVehicles = provider.vehicles
                .where((v) => v.status != VehicleStatus.maintenance)
                .length;

            final followTrips = [...activeTrips, ...scheduledTrips];
            final displayTrips = followTrips.isNotEmpty
                ? followTrips.take(3).toList()
                : provider.trips.take(2).toList();

            return RefreshIndicator(
              onRefresh: () async {
                await provider.reloadAll();
                if (mounted) setState(() => _lastSyncedAt = DateTime.now());
              },
              child: ListView(
                padding: const EdgeInsets.only(bottom: 20),
                children: [
                  FleetHeader(
                    eyebrow: 'FLEETGO  /  ĐIỀU PHỐI',
                    title: 'Tổng quan',
                    trailing: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: () => _showNotifications(context, provider),
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            Icons.notifications_none_rounded,
                            color: AppTheme.textPrimary,
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Hero Card tối (#173B2C) giống Figma 01
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(17),
                          decoration: BoxDecoration(
                            color: AppTheme.forestDark,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    AppFormatters.weekdayUpper(DateTime.now()),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.heroLabelText,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.forestMedium,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      provider.isTracking
                                          ? '●  Đang theo dõi GPS'
                                          : '●  Đã đồng bộ',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.limeSoftText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Đội xe hôm nay',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: _HeroStatBox(
                                      value:
                                          '${readyOrRunningVehicles.toString().padLeft(2, '0')}/${totalVehicles.toString().padLeft(2, '0')}',
                                      label: 'Xe hoạt động',
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _HeroStatBox(
                                      value: activeTrips.length
                                          .toString()
                                          .padLeft(2, '0'),
                                      label: 'Chuyến đang chạy',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Thao tác nhanh (3 ô trắng + icon nền #D9FB88)
                        const Text(
                          'Thao tác nhanh',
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
                              child: _QuickShortcutCard(
                                icon: Icons.calendar_today_outlined,
                                label: 'Lên lịch',
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const TripFormScreen(),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _QuickShortcutCard(
                                icon: Icons.location_on_outlined,
                                label: 'Theo dõi GPS',
                                onTap: () => widget.onNavigateTab(1),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _QuickShortcutCard(
                                icon: Icons.local_shipping_outlined,
                                label: 'Đội xe',
                                onTap: () => widget.onNavigateTab(3),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Chuyến cần theo dõi
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Chuyến cần theo dõi',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            InkWell(
                              onTap: () => widget.onNavigateTab(2),
                              child: const Text(
                                'Xem tất cả ›',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textEyebrow,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (displayTrips.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Center(
                              child: Text(
                                'Chưa có chuyến đi nào. Nhấn "Lên lịch" để tạo mới.',
                                style: TextStyle(color: AppTheme.textMuted),
                              ),
                            ),
                          )
                        else
                          ...displayTrips.map((trip) {
                            final driver =
                                provider.getDriverById(trip.driverId);
                            final isRunning =
                                trip.status == TripStatus.inProgress;
                            final isScheduled =
                                trip.status == TripStatus.scheduled;
                            final routeLabel = trip.waypoints.length >= 2
                                ? '${trip.waypoints.first.name.split(',').first} → ${trip.waypoints.last.name.split(',').first}'
                                : trip.title;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            ActiveTripScreen(tripId: trip.id!),
                                      ),
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(13),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              '#${trip.code}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.textEyebrow,
                                              ),
                                            ),
                                            StatusBadge(
                                              label: isScheduled
                                                  ? 'Chờ khởi hành'
                                                  : trip.status.label,
                                              backgroundColor: isRunning
                                                  ? AppTheme.softGreenBg
                                                  : (isScheduled
                                                      ? AppTheme.amberBg
                                                      : AppTheme.neutralBg),
                                              color: isRunning
                                                  ? AppTheme.softGreenText
                                                  : (isScheduled
                                                      ? AppTheme.amberText
                                                      : AppTheme.neutralText),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          routeLabel,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.textPrimary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.access_time_rounded,
                                              size: 15,
                                              color: AppTheme.textMuted,
                                            ),
                                            const SizedBox(width: 7),
                                            Expanded(
                                              child: Text(
                                                '${AppFormatters.time(trip.scheduledAt)}  ·  ${driver?.fullName ?? 'Chưa phân tài xế'}',
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: AppTheme.textMuted,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),

                        // Banner đồng bộ GPS cuối trang (theo Figma 01)
                        Material(
                          color: AppTheme.softGreenBg,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _syncGps(provider),
                            child: Padding(
                              padding: const EdgeInsets.all(11),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.wifi_rounded,
                                    size: 16,
                                    color: AppTheme.softGreenText,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Đang trực tuyến  ·  Đồng bộ GPS lúc ${AppFormatters.time(_lastSyncedAt)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.softGreenText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeroStatBox extends StatelessWidget {
  final String value;
  final String label;

  const _HeroStatBox({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.forestMedium,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: AppTheme.limeAccent,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppTheme.heroMutedText,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickShortcutCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickShortcutCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: AppTheme.limeAccent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
