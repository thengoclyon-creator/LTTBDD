import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/status_badge.dart';
import 'active_trip_screen.dart';
import 'trip_form_screen.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  TripStatus? _statusFilter;
  int? _driverFilter;

  Color _statusColor(TripStatus status) {
    switch (status) {
      case TripStatus.scheduled:
        return AppTheme.primaryColor;
      case TripStatus.inProgress:
        return Colors.green.shade700;
      case TripStatus.completed:
        return Colors.teal.shade700;
      case TripStatus.cancelled:
        return Colors.grey.shade600;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý Chuyến đi & Tài xế'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TripFormScreen()),
          );
        },
        icon: const Icon(Icons.add_road),
        label: const Text('Lên lịch chuyến'),
      ),
      body: Consumer<FleetProvider>(
        builder: (context, provider, _) {
          final filteredTrips = provider.trips.where((t) {
            if (_statusFilter != null && t.status != _statusFilter) {
              return false;
            }
            if (_driverFilter != null && t.driverId != _driverFilter) {
              return false;
            }
            return true;
          }).toList();

          return Column(
            children: [
              // Bộ lọc trạng thái & tài xế
              Container(
                color: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          FilterChip(
                            label: const Text('Tất cả'),
                            selected: _statusFilter == null,
                            onSelected: (_) =>
                                setState(() => _statusFilter = null),
                          ),
                          const SizedBox(width: 8),
                          ...TripStatus.values.map((st) => Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: FilterChip(
                                  label: Text(st.label),
                                  selected: _statusFilter == st,
                                  onSelected: (_) => setState(
                                    () => _statusFilter =
                                        _statusFilter == st ? null : st,
                                  ),
                                ),
                              )),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int?>(
                      initialValue: _driverFilter,
                      isDense: true,
                      decoration: const InputDecoration(
                        labelText: 'Lọc theo tài xế',
                        prefixIcon: Icon(Icons.person_search),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Tất cả tài xế'),
                        ),
                        ...provider.drivers.map((d) => DropdownMenuItem<int?>(
                              value: d.id,
                              child: Text(d.fullName),
                            )),
                      ],
                      onChanged: (v) => setState(() => _driverFilter = v),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filteredTrips.isEmpty
                    ? Center(
                        child: Text(
                          'Không có chuyến đi phù hợp bộ lọc',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
                        itemCount: filteredTrips.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final trip = filteredTrips[index];
                          final vehicle =
                              provider.getVehicleById(trip.vehicleId);
                          final driver = provider.getDriverById(trip.driverId);
                          final distKm = trip.actualDistanceKm > 0
                              ? trip.actualDistanceKm
                              : trip.plannedDistanceKm;

                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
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
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          trip.code,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.primaryColor,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            trip.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        StatusBadge(
                                          label: trip.status.label,
                                          color: _statusColor(trip.status),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Xe: ${vehicle?.plateNumber ?? '-'} (${vehicle?.name ?? '-'}) • Tài xế: ${driver?.fullName ?? '-'}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey.shade800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Khởi hành: ${AppFormatters.dateTime(trip.scheduledAt)} • ${trip.waypoints.length} điểm dừng',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                    const Divider(height: 18),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        _MiniMetric(
                                          icon: Icons.straighten,
                                          label: AppFormatters.km(distKm),
                                        ),
                                        _MiniMetric(
                                          icon: Icons.local_gas_station,
                                          label: AppFormatters.vnd(
                                              trip.effectiveFuelCost),
                                        ),
                                        _MiniMetric(
                                          icon: Icons.toll,
                                          label: AppFormatters.vnd(
                                              trip.totalTollFeeVnd),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MiniMetric({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.grey.shade700),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
