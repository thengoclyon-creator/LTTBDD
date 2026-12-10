import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../widgets/stat_summary_card.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final _calcDistCtrl = TextEditingController(text: '120');
  final _calcRateCtrl = TextEditingController(text: '9.5');
  final _calcPriceCtrl = TextEditingController(
    text: AppConstants.defaultGasolinePriceVnd.toStringAsFixed(0),
  );

  @override
  void dispose() {
    _calcDistCtrl.dispose();
    _calcRateCtrl.dispose();
    _calcPriceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thống kê Lộ phí & Chi phí Xăng'),
      ),
      body: Consumer<FleetProvider>(
        builder: (context, provider, _) {
          final stats = provider.getVehicleCostStats();
          final maxY = stats.fold<double>(
            100000,
            (prev, s) => s.totalCostVnd > prev ? s.totalCostVnd : prev,
          );

          final calcBreakdown = CostCalculatorService.calculateFuelCost(
            distanceKm: double.tryParse(_calcDistCtrl.text) ?? 0,
            consumptionPer100Km: double.tryParse(_calcRateCtrl.text) ?? 0,
            fuelPricePerLiter: double.tryParse(_calcPriceCtrl.text) ?? 0,
          );

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Tổng quan chi phí
              Row(
                children: [
                  Expanded(
                    child: StatSummaryCard(
                      title: 'Tổng chi phí xăng',
                      value: AppFormatters.vnd(provider.totalSystemFuelCost),
                      subtitle: AppFormatters.km(provider.totalSystemDistanceKm),
                      icon: Icons.local_gas_station,
                      color: Colors.deepOrange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatSummaryCard(
                      title: 'Tổng lộ phí trạm',
                      value: AppFormatters.vnd(provider.totalSystemTollCost),
                      subtitle: '${provider.tollLogs.length} lượt qua trạm',
                      icon: Icons.toll,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Biểu đồ chi phí xăng & lộ phí từng xe (fl_chart)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Biểu đồ Chi phí Xăng & Lộ phí theo từng xe',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Row(
                        children: [
                          _ChartLegend(color: Colors.deepOrange, label: 'Xăng/Dầu'),
                          SizedBox(width: 14),
                          _ChartLegend(
                              color: AppTheme.primaryColor, label: 'Phí trạm'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (stats.isEmpty)
                        const SizedBox(
                          height: 120,
                          child: Center(child: Text('Chưa có dữ liệu xe')),
                        )
                      else
                        SizedBox(
                          height: 220,
                          child: BarChart(
                            BarChartData(
                              maxY: maxY * 1.2,
                              barTouchData: BarTouchData(
                                enabled: true,
                                touchTooltipData: BarTouchTooltipData(
                                  getTooltipColor: (_) => Colors.blueGrey.shade900,
                                  getTooltipItem: (group, groupIdx, rod, rodIdx) {
                                    final item = stats[group.x.toInt()];
                                    final type =
                                        rodIdx == 0 ? 'Xăng/Dầu' : 'Phí trạm';
                                    return BarTooltipItem(
                                      '${item.vehicle.plateNumber}\n$type: ${AppFormatters.vnd(rod.toY)}',
                                      const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 48,
                                    getTitlesWidget: (val, _) => Text(
                                      AppFormatters.compactVnd(val),
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                  ),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (val, _) {
                                      final i = val.toInt();
                                      if (i < 0 || i >= stats.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          stats[i].vehicle.plateNumber,
                                          style: const TextStyle(fontSize: 10.5),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              barGroups: stats.asMap().entries.map((entry) {
                                final i = entry.key;
                                final s = entry.value;
                                return BarChartGroupData(
                                  x: i,
                                  barsSpace: 4,
                                  barRods: [
                                    BarChartRodData(
                                      toY: s.totalFuelCostVnd,
                                      color: Colors.deepOrange,
                                      width: 14,
                                      borderRadius:
                                          const BorderRadius.vertical(
                                              top: Radius.circular(4)),
                                    ),
                                    BarChartRodData(
                                      toY: s.totalTollFeeVnd,
                                      color: AppTheme.primaryColor,
                                      width: 14,
                                      borderRadius:
                                          const BorderRadius.vertical(
                                              top: Radius.circular(4)),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Chi tiết thống kê theo từng xe
              const Text(
                'Thống kê lộ phí & xăng theo từng xe',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...stats.map((s) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${s.vehicle.plateNumber} • ${s.vehicle.name}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              Text(
                                '${s.tripCount} chuyến',
                                style: TextStyle(
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '• Tổng quãng đường: ${AppFormatters.km(s.totalDistanceKm)} '
                            '(${AppFormatters.liters(s.totalFuelLiters)} nhiên liệu)\n'
                            '• Chi phí xăng/dầu: ${AppFormatters.vnd(s.totalFuelCostVnd)}\n'
                            '• Lộ phí qua trạm (${s.tollPassCount} lượt): ${AppFormatters.vnd(s.totalTollFeeVnd)}',
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey.shade800),
                          ),
                          const Divider(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Tổng chi phí xe:',
                                  style: TextStyle(fontWeight: FontWeight.w600)),
                              Text(
                                AppFormatters.vnd(s.totalCostVnd),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
              const SizedBox(height: 16),

              // Công cụ tính nhanh chi phí xăng cho chuyến đi
              Card(
                color: Colors.orange.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Công cụ tính nhanh chi phí xăng chuyến đi',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _calcDistCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Quãng đường (km)',
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _calcRateCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Định mức (L/100km)',
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _calcPriceCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Giá (đ/L)',
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Tiêu thụ: ${AppFormatters.liters(calcBreakdown.litersUsed)}  →  '
                        'Chi phí xăng: ${AppFormatters.vnd(calcBreakdown.fuelCostVnd)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                          color: Colors.deepOrange,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  final Color color;
  final String label;

  const _ChartLegend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12.5)),
      ],
    );
  }
}
