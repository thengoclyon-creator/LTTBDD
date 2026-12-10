import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/trip.dart';
import '../../providers/fleet_provider.dart';
import '../../services/cost_calculator_service.dart';
import '../../widgets/fleet_header.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final _calcDistCtrl = TextEditingController(text: '34.6');
  final _calcRateCtrl = TextEditingController(text: '8.5');
  final _calcPriceCtrl = TextEditingController(
    text: AppConstants.defaultGasolinePriceVnd.toStringAsFixed(0),
  );
  bool _showQuickCalc = false;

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
      body: SafeArea(
        bottom: false,
        child: Consumer<FleetProvider>(
          builder: (context, provider, _) {
            final stats = provider.getVehicleCostStats();
            final totalFuel = provider.totalSystemFuelCost;
            final totalToll = provider.totalSystemTollCost;
            final totalOperating = totalFuel + totalToll;

            final Trip? sampleTrip =
                provider.trips.isNotEmpty ? provider.trips.first : null;
            final sampleVehicle = sampleTrip != null
                ? provider.getVehicleById(sampleTrip.vehicleId)
                : null;
            final sampleDist = sampleTrip == null
                ? 0.0
                : (sampleTrip.actualDistanceKm > 0
                    ? sampleTrip.actualDistanceKm
                    : sampleTrip.plannedDistanceKm);
            final sampleRate = sampleVehicle?.fuelConsumptionPer100Km ?? 8.5;
            final samplePrice = sampleTrip?.fuelPricePerLiter ??
                AppConstants.defaultGasolinePriceVnd;
            final sampleFuelCost = CostCalculatorService.calculateFuelCost(
              distanceKm: sampleDist,
              consumptionPer100Km: sampleRate,
              fuelPricePerLiter: samplePrice,
            ).fuelCostVnd;
            final sampleToll = sampleTrip?.totalTollFeeVnd ?? 0.0;

            final customCalc = CostCalculatorService.calculateFuelCost(
              distanceKm: double.tryParse(_calcDistCtrl.text) ?? 0,
              consumptionPer100Km: double.tryParse(_calcRateCtrl.text) ?? 0,
              fuelPricePerLiter: double.tryParse(_calcPriceCtrl.text) ?? 0,
            );

            // Tạo dữ liệu biểu đồ theo từng xe (hoặc từng chuyến nếu ít xe)
            final maxChartY = stats.fold<double>(
              100000,
              (prev, s) => s.totalCostVnd > prev ? s.totalCostVnd : prev,
            );
            var peakIndex = 0;
            for (var i = 1; i < stats.length; i++) {
              if (stats[i].totalCostVnd > stats[peakIndex].totalCostVnd) {
                peakIndex = i;
              }
            }

            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const FleetHeader(
                  eyebrow: 'BÁO CÁO',
                  title: 'Chi phí vận hành',
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hero card tổng chi phí (#173B2C) giống Figma 08
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: AppTheme.forestDark,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'TỔNG CHI VẬN HÀNH',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.heroLabelText,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppTheme.forestMedium,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${provider.trips.length} CHUYẾN',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.limeSoftText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              AppFormatters.vnd(totalOperating),
                              style: const TextStyle(
                                fontSize: 29,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${AppFormatters.km(provider.totalSystemDistanceKm)}  ·  ${provider.tollLogs.length} lượt qua trạm BOT',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFD7E8DC),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Card biểu đồ cột theo xe (style xanh sage Figma 08)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Chi phí theo từng xe',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Xăng + BOT',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textEyebrow,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            if (stats.isEmpty)
                              const SizedBox(
                                height: 100,
                                child: Center(child: Text('Chưa có dữ liệu xe')),
                              )
                            else
                              SizedBox(
                                height: 138,
                                child: BarChart(
                                  BarChartData(
                                    maxY: maxChartY * 1.2,
                                    gridData: FlGridData(
                                      show: true,
                                      drawVerticalLine: false,
                                      getDrawingHorizontalLine: (_) =>
                                          const FlLine(
                                        color: Color(0xFFEAEFE9),
                                        strokeWidth: 1,
                                      ),
                                    ),
                                    barTouchData: BarTouchData(
                                      enabled: true,
                                      touchTooltipData: BarTouchTooltipData(
                                        getTooltipColor: (_) =>
                                            AppTheme.forestDark,
                                        getTooltipItem:
                                            (group, _, rod, __) {
                                          final s = stats[group.x.toInt()];
                                          return BarTooltipItem(
                                            '${s.vehicle.plateNumber}\n'
                                            'Xăng: ${AppFormatters.vnd(s.totalFuelCostVnd)}\n'
                                            'BOT: ${AppFormatters.vnd(s.totalTollFeeVnd)}',
                                            const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    titlesData: FlTitlesData(
                                      topTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false),
                                      ),
                                      rightTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false),
                                      ),
                                      leftTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          reservedSize: 44,
                                          getTitlesWidget: (val, _) => Text(
                                            AppFormatters.compactVnd(val),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.textMuted,
                                            ),
                                          ),
                                        ),
                                      ),
                                      bottomTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          getTitlesWidget: (val, _) {
                                            final idx = val.toInt();
                                            if (idx < 0 ||
                                                idx >= stats.length) {
                                              return const SizedBox.shrink();
                                            }
                                            return Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 6),
                                              child: Text(
                                                stats[idx]
                                                    .vehicle
                                                    .plateNumber,
                                                style: const TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.textMuted,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    borderData: FlBorderData(show: false),
                                    barGroups:
                                        stats.asMap().entries.map((entry) {
                                      final i = entry.key;
                                      final s = entry.value;
                                      final isPeak = i == peakIndex;
                                      return BarChartGroupData(
                                        x: i,
                                        barRods: [
                                          BarChartRodData(
                                            toY: s.totalCostVnd,
                                            width: 24,
                                            color: isPeak
                                                ? const Color(0xFF3A6A47)
                                                : const Color(0xFF9EC4A3),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(6),
                                            ),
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
                      const SizedBox(height: 13),

                      // Card Cơ cấu chi phí (giống Figma 08)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Cơ cấu chi phí',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _BreakdownRow(
                              dotColor: const Color(0xFF3A6A47),
                              label: 'Nhiên liệu',
                              amount: AppFormatters.vnd(totalFuel),
                            ),
                            const SizedBox(height: 8),
                            _BreakdownRow(
                              dotColor: const Color(0xFF9EC4A3),
                              label: 'Lộ phí BOT',
                              amount: AppFormatters.vnd(totalToll),
                            ),
                            const Divider(height: 18),
                            ...stats.map((s) => Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${s.vehicle.plateNumber} (${s.tollPassCount} trạm · ${AppFormatters.km(s.totalDistanceKm)})',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppTheme.textMuted,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        AppFormatters.vnd(s.totalCostVnd),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Card Ước tính nhiên liệu (#E8F3E9) giống Figma 08
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.softGreenBg,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Ước tính nhiên liệu',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                InkWell(
                                  onTap: () => setState(
                                      () => _showQuickCalc = !_showQuickCalc),
                                  child: Text(
                                    _showQuickCalc
                                        ? 'Thu gọn'
                                        : (sampleTrip != null
                                            ? '#${sampleTrip.code} · Tính thử'
                                            : 'Tính thử'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textEyebrow,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (_showQuickCalc) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _calcDistCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        filled: true,
                                        fillColor: Colors.white,
                                        labelText: 'Km',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _calcRateCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        filled: true,
                                        fillColor: Colors.white,
                                        labelText: 'L/100km',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _calcPriceCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        filled: true,
                                        fillColor: Colors.white,
                                        labelText: 'Giá (đ/L)',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              _FuelLine(
                                label: 'Lượng tiêu thụ ước tính',
                                value: AppFormatters.liters(
                                    customCalc.litersUsed),
                              ),
                              _FuelLine(
                                label: 'Chi phí ước tính',
                                value: AppFormatters.vnd(
                                    customCalc.fuelCostVnd),
                                bold: true,
                              ),
                            ] else ...[
                              _FuelLine(
                                label: 'Quãng đường  ×  Định mức',
                                value:
                                    '${AppFormatters.km(sampleDist)}  ×  $sampleRate L/100 km',
                              ),
                              const SizedBox(height: 6),
                              _FuelLine(
                                label: 'Giá nhiên liệu',
                                value: '${AppFormatters.vnd(samplePrice)}/L',
                              ),
                              const SizedBox(height: 6),
                              _FuelLine(
                                label: 'Chi phí ước tính',
                                value: AppFormatters.vnd(sampleFuelCost),
                                bold: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),

                      // Card Tạm tính dưới đáy giống Figma 08
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  sampleTrip != null
                                      ? 'Tạm tính #${sampleTrip.code}'
                                      : 'Tạm tính chuyến gần nhất',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  AppFormatters.vnd(
                                      sampleFuelCost + sampleToll),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${AppFormatters.vnd(sampleToll)} lộ phí BOT + ${AppFormatters.vnd(sampleFuelCost)} nhiên liệu ước tính',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textMuted,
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

class _BreakdownRow extends StatelessWidget {
  final Color dotColor;
  final String label;
  final String amount;

  const _BreakdownRow({
    required this.dotColor,
    required this.label,
    required this.amount,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.textMuted,
            ),
          ),
        ),
        Text(
          amount,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _FuelLine extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _FuelLine({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 12 : 11.5,
            fontWeight: FontWeight.w500,
            color: bold ? AppTheme.textPrimary : AppTheme.textMuted,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 12.5 : 11.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}
