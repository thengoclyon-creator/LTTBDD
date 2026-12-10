import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fleet_header.dart';
import '../../widgets/status_badge.dart';
import '../map/route_optimizer_screen.dart';
import 'active_trip_screen.dart';
import 'trip_form_screen.dart';

class TripsScreen extends StatefulWidget {
  final ValueChanged<int>? onNavigateTab;
  final ValueChanged<int>? onOpenTripMap;

  const TripsScreen({
    super.key,
    this.onNavigateTab,
    this.onOpenTripMap,
  });

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  // 0: Tất cả, 1: Đang chạy, 2: Đã lên lịch
  int _filterIndex = 0;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  ({Color bg, Color fg, String label}) _badgeStyle(TripStatus status) {
    switch (status) {
      case TripStatus.inProgress:
        return (
          bg: AppTheme.softGreenBg,
          fg: AppTheme.softGreenText,
          label: 'Đang chạy',
        );
      case TripStatus.scheduled:
        return (
          bg: AppTheme.amberBg,
          fg: AppTheme.amberText,
          label: 'Đã lên lịch',
        );
      case TripStatus.completed:
        return (
          bg: AppTheme.neutralBg,
          fg: AppTheme.neutralText,
          label: 'Hoàn thành',
        );
      case TripStatus.cancelled:
        return (
          bg: AppTheme.neutralBg,
          fg: AppTheme.neutralText,
          label: 'Đã hủy',
        );
    }
  }

  void _openNewTrip() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TripFormScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<FleetProvider>(
          builder: (context, provider, _) {
            final query = _searchCtrl.text.trim().toLowerCase();
            final filteredTrips = provider.trips.where((t) {
              if (_filterIndex == 1 && t.status != TripStatus.inProgress) {
                return false;
              }
              if (_filterIndex == 2 && t.status != TripStatus.scheduled) {
                return false;
              }
              if (query.isNotEmpty) {
                final waypointsText =
                    t.waypoints.map((w) => w.name.toLowerCase()).join(' ');
                final match = t.code.toLowerCase().contains(query) ||
                    t.title.toLowerCase().contains(query) ||
                    waypointsText.contains(query);
                if (!match) return false;
              }
              return true;
            }).toList();

            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                FleetHeader(
                  eyebrow: 'ĐIỀU PHỐI',
                  title: 'Chuyến đi',
                  trailing: Material(
                    color: AppTheme.limeAccent,
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: _openNewTrip,
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.add_rounded,
                          color: AppTheme.textPrimary,
                          size: 22,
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
                      // Segmented control theo Figma 02
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppTheme.segmentedBg,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Row(
                          children: [
                            _SegmentTab(
                              label: 'Tất cả',
                              selected: _filterIndex == 0,
                              onTap: () => setState(() => _filterIndex = 0),
                            ),
                            _SegmentTab(
                              label: 'Đang chạy',
                              selected: _filterIndex == 1,
                              onTap: () => setState(() => _filterIndex = 1),
                            ),
                            _SegmentTab(
                              label: 'Đã lên lịch',
                              selected: _filterIndex == 2,
                              onTap: () => setState(() => _filterIndex = 2),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Thanh tìm kiếm
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textPrimary,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Colors.white,
                            hintText: 'Tìm mã chuyến hoặc điểm đến',
                            hintStyle: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textMuted,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 19,
                              color: AppTheme.textMuted,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 17),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Tiêu đề ngày & số chuyến hiển thị
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppFormatters.shortWeekdayDate(DateTime.now()),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            '${filteredTrips.length} chuyến hiển thị',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textEyebrow,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (filteredTrips.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Center(
                            child: Text(
                              'Không có chuyến đi phù hợp',
                              style: TextStyle(color: AppTheme.textMuted),
                            ),
                          ),
                        )
                      else
                        ...filteredTrips.map((trip) {
                          final driver = provider.getDriverById(trip.driverId);
                          final badge = _badgeStyle(trip.status);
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
                                            label: badge.label,
                                            backgroundColor: badge.bg,
                                            color: badge.fg,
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
                                              '${AppFormatters.time(trip.scheduledAt)}  ·  ${driver?.fullName ?? '-'}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w500,
                                                color: AppTheme.textMuted,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (trip.status ==
                                                  TripStatus.scheduled ||
                                              trip.status ==
                                                  TripStatus.inProgress)
                                            InkWell(
                                              onTap: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        RouteOptimizerScreen(
                                                      tripId: trip.id,
                                                    ),
                                                  ),
                                                );
                                              },
                                              child: const Padding(
                                                padding: EdgeInsets.symmetric(
                                                    horizontal: 4, vertical: 2),
                                                child: Text(
                                                  'Tối ưu ›',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppTheme.textEyebrow,
                                                  ),
                                                ),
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

                      const SizedBox(height: 4),
                      // Nút CTA cuối danh sách theo Figma 02
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _openNewTrip,
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text('Lên lịch chuyến mới'),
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

class _SegmentTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppTheme.textPrimary : AppTheme.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
