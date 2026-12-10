import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/vehicle.dart';
import '../../providers/fleet_provider.dart';

class VehicleFormDialog extends StatefulWidget {
  final Vehicle? vehicle;

  const VehicleFormDialog({super.key, this.vehicle});

  @override
  State<VehicleFormDialog> createState() => _VehicleFormDialogState();
}

class _VehicleFormDialogState extends State<VehicleFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _plateCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _typeCtrl;
  late final TextEditingController _capacityCtrl;
  late final TextEditingController _consumptionCtrl;
  late final TextEditingController _tollMulCtrl;
  late final TextEditingController _odometerCtrl;
  late final TextEditingController _phoneCtrl;
  late FuelType _fuelType;
  late VehicleStatus _status;

  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    _plateCtrl = TextEditingController(text: v?.plateNumber ?? '');
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _typeCtrl = TextEditingController(text: v?.vehicleType ?? 'Xe tải nhẹ 1.5T');
    _capacityCtrl =
        TextEditingController(text: (v?.capacityTons ?? 1.5).toString());
    _consumptionCtrl = TextEditingController(
        text: (v?.fuelConsumptionPer100Km ?? 9.0).toString());
    _tollMulCtrl =
        TextEditingController(text: (v?.tollMultiplier ?? 1.0).toString());
    _odometerCtrl =
        TextEditingController(text: (v?.odometerKm ?? 0).toStringAsFixed(0));
    _phoneCtrl = TextEditingController(text: v?.phoneDeviceId ?? '');
    _fuelType = v?.fuelType ?? FuelType.diesel;
    _status = v?.status ?? VehicleStatus.available;
  }

  @override
  void dispose() {
    _plateCtrl.dispose();
    _nameCtrl.dispose();
    _typeCtrl.dispose();
    _capacityCtrl.dispose();
    _consumptionCtrl.dispose();
    _tollMulCtrl.dispose();
    _odometerCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final vehicle = Vehicle(
      id: widget.vehicle?.id,
      plateNumber: _plateCtrl.text.trim().toUpperCase(),
      name: _nameCtrl.text.trim(),
      vehicleType: _typeCtrl.text.trim(),
      capacityTons: double.tryParse(_capacityCtrl.text) ?? 1.5,
      fuelConsumptionPer100Km: double.tryParse(_consumptionCtrl.text) ?? 9.0,
      fuelType: _fuelType,
      tollMultiplier: double.tryParse(_tollMulCtrl.text) ?? 1.0,
      odometerKm: double.tryParse(_odometerCtrl.text) ?? 0,
      status: _status,
      phoneDeviceId:
          _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
    );

    await context.read<FleetProvider>().saveVehicle(vehicle);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.vehicle != null;
    return AlertDialog(
      title: Text(isEdit ? 'Cập nhật thông tin xe' : 'Thêm xe mới'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _plateCtrl,
                  decoration: const InputDecoration(labelText: 'Biển số xe *'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Nhập biển số' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Tên / Hãng xe *'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Nhập tên xe' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _typeCtrl,
                  decoration: const InputDecoration(labelText: 'Loại xe'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _capacityCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Tải trọng (tấn)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _consumptionCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Định mức (L/100km)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<FuelType>(
                        initialValue: _fuelType,
                        decoration: const InputDecoration(labelText: 'Nhiên liệu'),
                        items: FuelType.values
                            .map((f) => DropdownMenuItem(
                                  value: f,
                                  child: Text(f.label),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _fuelType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _tollMulCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Hệ số phí trạm'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _odometerCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Số ODO (km)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<VehicleStatus>(
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: 'Trạng thái'),
                        items: VehicleStatus.values
                            .map((s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(s.label),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phoneCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mã điện thoại gắn trên xe',
                    hintText: 'VD: PHONE-XE-04',
                  ),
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
          child: Text(isEdit ? 'Lưu' : 'Thêm xe'),
        ),
      ],
    );
  }
}
