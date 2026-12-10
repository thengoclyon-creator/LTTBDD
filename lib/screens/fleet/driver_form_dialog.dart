import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/driver.dart';
import '../../providers/fleet_provider.dart';

class DriverFormDialog extends StatefulWidget {
  final Driver? driver;

  const DriverFormDialog({super.key, this.driver});

  @override
  State<DriverFormDialog> createState() => _DriverFormDialogState();
}

class _DriverFormDialogState extends State<DriverFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _licenseNumCtrl;
  late String _licenseClass;
  int? _defaultVehicleId;
  late DriverStatus _status;

  @override
  void initState() {
    super.initState();
    final d = widget.driver;
    _nameCtrl = TextEditingController(text: d?.fullName ?? '');
    _phoneCtrl = TextEditingController(text: d?.phone ?? '');
    _licenseNumCtrl = TextEditingController(text: d?.licenseNumber ?? '');
    _licenseClass = d?.licenseClass ?? 'C';
    _defaultVehicleId = d?.defaultVehicleId;
    _status = d?.status ?? DriverStatus.available;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _licenseNumCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final driver = Driver(
      id: widget.driver?.id,
      fullName: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      licenseNumber: _licenseNumCtrl.text.trim(),
      licenseClass: _licenseClass,
      defaultVehicleId: _defaultVehicleId,
      status: _status,
    );
    await context.read<FleetProvider>().saveDriver(driver);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = context.read<FleetProvider>().vehicles;
    final isEdit = widget.driver != null;

    return AlertDialog(
      title: Text(isEdit ? 'Cập nhật tài xế' : 'Thêm tài xế mới'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Họ và tên *'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Nhập họ tên' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Số điện thoại *'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Nhập SĐT' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _licenseNumCtrl,
                        decoration: const InputDecoration(labelText: 'Số GPLX *'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Nhập GPLX' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _licenseClass,
                        decoration: const InputDecoration(labelText: 'Hạng'),
                        items: const ['B2', 'C', 'D', 'FC']
                            .map((c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _licenseClass = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: vehicles.any((v) => v.id == _defaultVehicleId)
                      ? _defaultVehicleId
                      : null,
                  decoration: const InputDecoration(labelText: 'Xe phụ trách chính'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Chưa gán xe cố định'),
                    ),
                    ...vehicles.map((v) => DropdownMenuItem<int?>(
                          value: v.id,
                          child: Text('${v.plateNumber} (${v.name})'),
                        )),
                  ],
                  onChanged: (v) => setState(() => _defaultVehicleId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<DriverStatus>(
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Trạng thái'),
                  items: DriverStatus.values
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEdit ? 'Lưu' : 'Thêm tài xế'),
        ),
      ],
    );
  }
}
