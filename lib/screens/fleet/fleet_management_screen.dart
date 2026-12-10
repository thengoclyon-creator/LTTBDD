import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/driver.dart';
import '../../models/toll_station.dart';
import '../../models/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/status_badge.dart';
import 'driver_form_dialog.dart';
import 'vehicle_form_dialog.dart';

class FleetManagementScreen extends StatefulWidget {
  const FleetManagementScreen({super.key});

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Color _vehicleStatusColor(VehicleStatus status) {
    switch (status) {
      case VehicleStatus.available:
        return Colors.green.shade700;
      case VehicleStatus.onTrip:
        return AppTheme.primaryColor;
      case VehicleStatus.maintenance:
        return Colors.orange.shade800;
    }
  }

  Color _driverStatusColor(DriverStatus status) {
    switch (status) {
      case DriverStatus.available:
        return Colors.green.shade700;
      case DriverStatus.driving:
        return AppTheme.primaryColor;
      case DriverStatus.offDuty:
        return Colors.grey.shade700;
    }
  }

  Future<void> _showAddTollDialog(BuildContext context, [TollStation? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final routeCtrl = TextEditingController(text: existing?.routeName ?? '');
    final latCtrl =
        TextEditingController(text: (existing?.latitude ?? 10.81).toString());
    final lngCtrl =
        TextEditingController(text: (existing?.longitude ?? 106.75).toString());
    final feeCtrl = TextEditingController(
        text: (existing?.baseFeeVnd ?? 35000).toStringAsFixed(0));

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Thêm trạm thu phí' : 'Sửa trạm thu phí'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Tên trạm thu phí'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: routeCtrl,
                decoration: const InputDecoration(labelText: 'Tuyến đường'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: latCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Vĩ độ (Lat)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lngCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Kinh độ (Lng)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Phí cơ bản (VNĐ)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final station = TollStation(
                id: existing?.id,
                name: nameCtrl.text.trim(),
                routeName: routeCtrl.text.trim(),
                latitude: double.tryParse(latCtrl.text) ?? 10.81,
                longitude: double.tryParse(lngCtrl.text) ?? 106.75,
                baseFeeVnd: double.tryParse(feeCtrl.text) ?? 35000,
              );
              await context.read<FleetProvider>().saveTollStation(station);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý Đội xe & Tài xế'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: AppTheme.accentAmber,
          tabs: const [
            Tab(icon: Icon(Icons.local_shipping), text: 'Xe (n)'),
            Tab(icon: Icon(Icons.badge), text: 'Tài xế (m)'),
            Tab(icon: Icon(Icons.toll), text: 'Trạm thu phí'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_tabController.index == 0) {
            showDialog(
              context: context,
              builder: (_) => const VehicleFormDialog(),
            );
          } else if (_tabController.index == 1) {
            showDialog(
              context: context,
              builder: (_) => const DriverFormDialog(),
            );
          } else {
            _showAddTollDialog(context);
          }
        },
        icon: const Icon(Icons.add),
        label: Text(
          _tabController.index == 0
              ? 'Thêm xe'
              : (_tabController.index == 1 ? 'Thêm tài xế' : 'Thêm trạm'),
        ),
      ),
      body: Consumer<FleetProvider>(
        builder: (context, provider, _) {
          return TabBarView(
            controller: _tabController,
            children: [
              // Tab 1: Quản lý xe
              ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                itemCount: provider.vehicles.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final v = provider.vehicles[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: CircleAvatar(
                        backgroundColor:
                            AppTheme.primaryColor.withValues(alpha: 0.1),
                        child: const Icon(Icons.local_shipping,
                            color: AppTheme.primaryColor),
                      ),
                      title: Row(
                        children: [
                          Text(
                            v.plateNumber,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              v.name,
                              style: TextStyle(color: Colors.grey.shade700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          StatusBadge(
                            label: v.status.label,
                            color: _vehicleStatusColor(v.status),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${v.vehicleType} • Tải ${v.capacityTons} tấn • ${v.fuelType.label}\n'
                          'Định mức: ${v.fuelConsumptionPer100Km} L/100km • Hệ số trạm: x${v.tollMultiplier} • ODO: ${v.odometerKm.toStringAsFixed(0)} km\n'
                          'Thiết bị ĐT: ${v.phoneDeviceId ?? 'Chưa gắn'}',
                          style: TextStyle(
                              fontSize: 12.5, color: Colors.grey.shade700),
                        ),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          if (action == 'edit') {
                            showDialog(
                              context: context,
                              builder: (_) => VehicleFormDialog(vehicle: v),
                            );
                          } else if (action == 'delete' && v.id != null) {
                            await provider.deleteVehicle(v.id!);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Sửa')),
                          PopupMenuItem(value: 'delete', child: Text('Xóa')),
                        ],
                      ),
                    ),
                  );
                },
              ),

              // Tab 2: Quản lý tài xế
              ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                itemCount: provider.drivers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final d = provider.drivers[index];
                  final defaultVehicle = d.defaultVehicleId != null
                      ? provider.getVehicleById(d.defaultVehicleId!)
                      : null;
                  final tripCount = provider.trips
                      .where((t) => t.driverId == d.id)
                      .length;

                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: CircleAvatar(
                        backgroundColor:
                            AppTheme.secondaryColor.withValues(alpha: 0.12),
                        child: const Icon(Icons.person,
                            color: AppTheme.secondaryColor),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              d.fullName,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          StatusBadge(
                            label: d.status.label,
                            color: _driverStatusColor(d.status),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'SĐT: ${d.phone} • GPLX: ${d.licenseNumber} (Hạng ${d.licenseClass})\n'
                          'Xe chính: ${defaultVehicle != null ? "${defaultVehicle.plateNumber} (${defaultVehicle.name})" : "Chưa gán"} • Số chuyến: $tripCount',
                          style: TextStyle(
                              fontSize: 12.5, color: Colors.grey.shade700),
                        ),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          if (action == 'edit') {
                            showDialog(
                              context: context,
                              builder: (_) => DriverFormDialog(driver: d),
                            );
                          } else if (action == 'delete' && d.id != null) {
                            await provider.deleteDriver(d.id!);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Sửa')),
                          PopupMenuItem(value: 'delete', child: Text('Xóa')),
                        ],
                      ),
                    ),
                  );
                },
              ),

              // Tab 3: Quản lý trạm thu phí
              ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                itemCount: provider.tollStations.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final s = provider.tollStations[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: CircleAvatar(
                        backgroundColor: Colors.amber.shade100,
                        child: Icon(Icons.toll, color: Colors.orange.shade900),
                      ),
                      title: Text(
                        s.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${s.routeName}\n'
                          'Phí cơ bản: ${AppFormatters.vnd(s.baseFeeVnd)} • GPS: ${s.latitude.toStringAsFixed(4)}, ${s.longitude.toStringAsFixed(4)}',
                          style: TextStyle(
                              fontSize: 12.5, color: Colors.grey.shade700),
                        ),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          if (action == 'edit') {
                            await _showAddTollDialog(context, s);
                          } else if (action == 'delete' && s.id != null) {
                            await provider.deleteTollStation(s.id!);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Sửa')),
                          PopupMenuItem(value: 'delete', child: Text('Xóa')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
