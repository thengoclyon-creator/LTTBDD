import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/driver.dart';
import '../../models/trip.dart';
import '../../models/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/stat_summary_card.dart';
import '../../widgets/status_badge.dart';
import '../trips/active_trip_screen.dart';
import '../trips/trip_form_screen.dart';

class DashboardScreen extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('FleetTrack VN', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(
              'Điều hành đội xe • Lộ trình OSM • Phí trạm & Xăng',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cập nhật GPS hiện tại',
            icon: const Icon(Icons.my_location),
            onPressed: () async {
              final provider = context.read<FleetProvider>();
              final pos = await provider.refreshCurrentLocation();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    pos != null
                        ? 'Vị trí GPS: ${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}'
                        : (provider.locationError ?? 'Không lấy được GPS'),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer<FleetProvider>(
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
          final availableVehicles = provider.vehicles
              .where((v) => v.status == VehicleStatus.available)
              .length;
          final availableDrivers = provider.drivers
              .where((d) => d.status == DriverStatus.available)
              .length;

          return RefreshIndicator(
            onRefresh: provider.reloadAll,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 4 ô KPI tổng hợp
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.45,
                  children: [
                    StatSummaryCard(
                      title: 'Đội xe hoạt động',
                      value: '$availableVehicles / ${provider.vehicles.length} xe',
                      subtitle: '${provider.drivers.length} tài xế ($availableDrivers rảnh)',
                      icon: Icons.local_shipping,
                      color: AppTheme.primaryColor,
                    ),
                    StatSummaryCard(
                      title: 'Chuyến giao hàng',
                      value: '${provider.trips.length} chuyến',
                      subtitle:
                          '${activeTrips.length} đang chạy • ${scheduledTrips.length} lịch hẹn',
                      icon: Icons.route,
                      color: AppTheme.secondaryColor,
                    ),
                    StatSummaryCard(
                      title: 'Tổng chi phí xăng',
                      value: AppFormatters.compactVnd(provider.totalSystemFuelCost),
                      subtitle: AppFormatters.km(provider.totalSystemDistanceKm),
                      icon: Icons.local_gas_station,
                      color: Colors.deepOrange,
                    ),
                    StatSummaryCard(
                      title: 'Tổng lộ phí trạm',
                      value: AppFormatters.compactVnd(provider.totalSystemTollCost),
                      subtitle: '${provider.tollLogs.length} lượt qua trạm',
                      icon: Icons.toll,
                      color: AppTheme.accentAmber,
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Lối tắt thao tác nhanh
                const Text(
                  'Thao tác nhanh',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionTile(
                        icon: Icons.add_road,
                        label: 'Lên lịch chuyến',
                        color: AppTheme.primaryColor,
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
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionTile(
                        icon: Icons.alt_route,
                        label: 'Gợi ý lộ trình',
                        color: AppTheme.secondaryColor,
                        onTap: () => onNavigateTab(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionTile(
                        icon: Icons.analytics,
                        label: 'Báo cáo phí',
                        color: Colors.deepOrange,
                        onTap: () => onNavigateTab(4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Chuyến đang chạy hoặc sắp khởi hành
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Chuyến cần theo dõi',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    TextButton(
                      onPressed: () => onNavigateTab(1),
                      child: const Text('Xem tất cả'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (activeTrips.isEmpty && scheduledTrips.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.directions_car_filled,
                              size: 40, color: Colors.grey.shade400),
                          const SizedBox(height: 8),
                          const Text('Chưa có chuyến đang chạy hoặc đã lên lịch'),
                        ],
                      ),
                    ),
                  )
                else
                  ...[...activeTrips, ...scheduledTrips].take(4).map((trip) {
                    final vehicle = provider.getVehicleById(trip.vehicleId);
                    final driver = provider.getDriverById(trip.driverId);
                    final isRunning = trip.status == TripStatus.inProgress;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: isRunning
                                ? Colors.green.shade100
                                : Colors.blue.shade50,
                            child: Icon(
                              isRunning ? Icons.gps_fixed : Icons.schedule,
                              color: isRunning
                                  ? Colors.green.shade700
                                  : AppTheme.primaryColor,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${trip.code} • ${trip.title}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              StatusBadge(
                                label: trip.status.label,
                                color: isRunning
                                    ? Colors.green.shade700
                                    : AppTheme.primaryColor,
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Xe: ${vehicle?.plateNumber ?? '-'} • Tài xế: ${driver?.fullName ?? '-'}\n'
                              'Lịch: ${AppFormatters.dateTime(trip.scheduledAt)} • ${AppFormatters.km(trip.plannedDistanceKm)}',
                              style: TextStyle(
                                  fontSize: 12.5, color: Colors.grey.shade700),
                            ),
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ActiveTripScreen(tripId: trip.id!),
                                ),
                              );
                            },
                            child: Text(isRunning ? 'Theo dõi' : 'Chạy'),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Ink(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
