import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/driver.dart';
import '../../models/toll_station.dart';
import '../../models/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fleet_header.dart';
import '../../widgets/status_badge.dart';
import 'driver_form_dialog.dart';
import 'vehicle_form_dialog.dart';

class FleetManagementScreen extends StatefulWidget {
  const FleetManagementScreen({super.key});

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen> {
  // 0: Phương tiện (màn hình 06), 1: Tài xế (màn hình 07)
  int _segmentIndex = 0;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  ({Color bg, Color fg}) _vehicleColors(VehicleStatus status) {
    switch (status) {
      case VehicleStatus.onTrip:
        return (bg: AppTheme.softGreenBg, fg: AppTheme.softGreenText);
      case VehicleStatus.available:
        return (bg: AppTheme.neutralBg, fg: AppTheme.neutralText);
      case VehicleStatus.maintenance:
        return (bg: AppTheme.amberBg, fg: AppTheme.amberText);
    }
  }

  ({Color bg, Color fg}) _driverColors(DriverStatus status) {
    switch (status) {
      case DriverStatus.driving:
        return (bg: AppTheme.softGreenBg, fg: AppTheme.softGreenText);
      case DriverStatus.available:
        return (bg: AppTheme.neutralBg, fg: AppTheme.neutralText);
      case DriverStatus.offDuty:
        return (bg: AppTheme.amberBg, fg: AppTheme.amberText);
    }
  }

  Future<void> _openTollStationsSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Consumer<FleetProvider>(
        builder: (context, provider, _) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Danh mục Trạm thu phí BOT',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _showAddTollDialog(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Thêm trạm'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: provider.tollStations.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final s = provider.tollStations[index];
                    return Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppTheme.amberBg,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: const Icon(Icons.toll,
                                color: AppTheme.amberText, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${s.routeName} · ${AppFormatters.vnd(s.baseFeeVnd)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _showAddTollDialog(context, s),
                          ),
                          if (s.id != null)
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => provider.deleteTollStation(s.id!),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddTollDialog(BuildContext context,
      [TollStation? existing]) async {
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
        title: Text(existing == null ? 'Thêm trạm BOT' : 'Sửa trạm BOT'),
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
                      decoration: const InputDecoration(labelText: 'Vĩ độ'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lngCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Kinh độ'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Phí cơ bản (VNĐ)'),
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

  void _openAddDialog() {
    if (_segmentIndex == 0) {
      showDialog(
        context: context,
        builder: (_) => const VehicleFormDialog(),
      );
    } else {
      showDialog(
        context: context,
        builder: (_) => const DriverFormDialog(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVehicles = _segmentIndex == 0;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<FleetProvider>(
          builder: (context, provider, _) {
            final query = _searchCtrl.text.trim().toLowerCase();

            final filteredVehicles = provider.vehicles.where((v) {
              if (query.isEmpty) return true;
              return v.plateNumber.toLowerCase().contains(query) ||
                  v.name.toLowerCase().contains(query) ||
                  v.vehicleType.toLowerCase().contains(query);
            }).toList();

            final filteredDrivers = provider.drivers.where((d) {
              if (query.isEmpty) return true;
              return d.fullName.toLowerCase().contains(query) ||
                  d.phone.toLowerCase().contains(query) ||
                  d.licenseNumber.toLowerCase().contains(query);
            }).toList();

            final totalVehicles = provider.vehicles.length;
            final activeVehicles = provider.vehicles
                .where((v) => v.status != VehicleStatus.maintenance)
                .length;
            final maintenanceVehicles = provider.vehicles
                .where((v) => v.status == VehicleStatus.maintenance)
                .length;

            final totalDrivers = provider.drivers.length;
            final drivingDrivers = provider.drivers
                .where((d) => d.status == DriverStatus.driving)
                .length;
            final availableDrivers = provider.drivers
                .where((d) => d.status == DriverStatus.available)
                .length;

            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                FleetHeader(
                  eyebrow: 'ĐỘI XE',
                  title: isVehicles ? 'Quản lý xe' : 'Quản lý tài xế',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _openTollStationsSheet(context),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 10, vertical: 10),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.toll,
                                    size: 16, color: AppTheme.amberText),
                                SizedBox(width: 4),
                                Text(
                                  'BOT',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: AppTheme.limeAccent,
                        borderRadius: BorderRadius.circular(13),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: _openAddDialog,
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
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Bộ chuyển Phương tiện / Tài xế (giống Figma 06 & 07)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppTheme.segmentedBg,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Row(
                          children: [
                            _SegmentPill(
                              label: 'Phương tiện',
                              selected: isVehicles,
                              onTap: () => setState(() {
                                _segmentIndex = 0;
                                _searchCtrl.clear();
                              }),
                            ),
                            _SegmentPill(
                              label: 'Tài xế',
                              selected: !isVehicles,
                              onTap: () => setState(() {
                                _segmentIndex = 1;
                                _searchCtrl.clear();
                              }),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Card thống kê tối #173B2C (giống Figma 06 & 07)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.forestDark,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVehicles
                                  ? 'CƠ CẤU ĐỘI XE'
                                  : 'LỰC LƯỢNG TÀI XẾ',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.heroLabelText,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: isVehicles
                                  ? [
                                      _DarkMetric(
                                        value: totalVehicles
                                            .toString()
                                            .padLeft(2, '0'),
                                        label: 'Tổng số xe',
                                      ),
                                      _DarkMetric(
                                        value: activeVehicles
                                            .toString()
                                            .padLeft(2, '0'),
                                        label: 'Hoạt động',
                                      ),
                                      _DarkMetric(
                                        value: maintenanceVehicles
                                            .toString()
                                            .padLeft(2, '0'),
                                        label: 'Bảo dưỡng',
                                      ),
                                    ]
                                  : [
                                      _DarkMetric(
                                        value: totalDrivers
                                            .toString()
                                            .padLeft(2, '0'),
                                        label: 'Tổng tài xế',
                                      ),
                                      _DarkMetric(
                                        value: drivingDrivers
                                            .toString()
                                            .padLeft(2, '0'),
                                        label: 'Đang chạy',
                                      ),
                                      _DarkMetric(
                                        value: availableDrivers
                                            .toString()
                                            .padLeft(2, '0'),
                                        label: 'Sẵn sàng',
                                      ),
                                    ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Thanh tìm kiếm
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 12.5),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white,
                          hintText: isVehicles
                              ? 'Tìm theo biển số hoặc loại xe'
                              : 'Tìm theo tên hoặc số GPLX tài xế',
                          hintStyle: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: AppTheme.textMuted,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(13),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(13),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isVehicles
                                ? 'Danh sách phương tiện'
                                : 'Danh sách tài xế',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            isVehicles
                                ? '${filteredVehicles.length} xe hiển thị'
                                : '${filteredDrivers.length} tài xế hiển thị',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textEyebrow,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (isVehicles)
                        ...filteredVehicles.map((v) {
                          final colors = _vehicleColors(v.status);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(15),
                                onTap: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) =>
                                        VehicleFormDialog(vehicle: v),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(13),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 37,
                                        height: 37,
                                        decoration: BoxDecoration(
                                          color: AppTheme.softGreenBg,
                                          borderRadius:
                                              BorderRadius.circular(11),
                                        ),
                                        child: const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 19,
                                          color: AppTheme.softGreenText,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              v.plateNumber,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${v.vehicleType} · ${v.fuelConsumptionPer100Km} L/100km',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: AppTheme.textMuted,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      StatusBadge(
                                        label: v.status.label,
                                        backgroundColor: colors.bg,
                                        color: colors.fg,
                                      ),
                                      PopupMenuButton<String>(
                                        iconSize: 18,
                                        onSelected: (action) async {
                                          if (action == 'edit') {
                                            showDialog(
                                              context: context,
                                              builder: (_) =>
                                                  VehicleFormDialog(vehicle: v),
                                            );
                                          } else if (action == 'delete' &&
                                              v.id != null) {
                                            await provider.deleteVehicle(v.id!);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'edit', child: Text('Sửa')),
                                          PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Xóa')),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        })
                      else
                        ...filteredDrivers.map((d) {
                          final colors = _driverColors(d.status);
                          final defaultVeh = d.defaultVehicleId != null
                              ? provider.getVehicleById(d.defaultVehicleId!)
                              : null;
                          final code =
                              'TX-${(d.id ?? 1).toString().padLeft(3, '0')}';

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(15),
                                onTap: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) =>
                                        DriverFormDialog(driver: d),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(13),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 37,
                                        height: 37,
                                        decoration: BoxDecoration(
                                          color: AppTheme.softGreenBg,
                                          borderRadius:
                                              BorderRadius.circular(11),
                                        ),
                                        child: const Icon(
                                          Icons.person_outline_rounded,
                                          size: 19,
                                          color: AppTheme.softGreenText,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              d.fullName,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '$code · ${defaultVeh != null ? "Xe ${defaultVeh.plateNumber}" : d.phone}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: AppTheme.textMuted,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      StatusBadge(
                                        label: d.status.label,
                                        backgroundColor: colors.bg,
                                        color: colors.fg,
                                      ),
                                      PopupMenuButton<String>(
                                        iconSize: 18,
                                        onSelected: (action) async {
                                          if (action == 'edit') {
                                            showDialog(
                                              context: context,
                                              builder: (_) =>
                                                  DriverFormDialog(driver: d),
                                            );
                                          } else if (action == 'delete' &&
                                              d.id != null) {
                                            await provider.deleteDriver(d.id!);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'edit', child: Text('Sửa')),
                                          PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Xóa')),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),

                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _openAddDialog,
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: Text(
                            isVehicles ? 'Thêm phương tiện' : 'Thêm tài xế',
                          ),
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

class _SegmentPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentPill({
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

class _DarkMetric extends StatelessWidget {
  final String value;
  final String label;

  const _DarkMetric({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 23,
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
              color: Color(0xFFE3F0E7),
            ),
          ),
        ],
      ),
    );
  }
}
