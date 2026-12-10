import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_delivery_app/models/toll_station.dart';
import 'package:fleet_delivery_app/services/cost_calculator_service.dart';

void main() {
  group('CostCalculatorService', () {
    test('tính chính xác lượng nhiên liệu và chi phí xăng', () {
      final result = CostCalculatorService.calculateFuelCost(
        distanceKm: 100,
        consumptionPer100Km: 8.5,
        fuelPricePerLiter: 20000,
      );

      expect(result.litersUsed, closeTo(8.5, 0.001));
      expect(result.fuelCostVnd, closeTo(170000, 0.01));
    });

    test('xử lý giá trị âm an toàn về 0', () {
      final result = CostCalculatorService.calculateFuelCost(
        distanceKm: -10,
        consumptionPer100Km: 10,
        fuelPricePerLiter: 21000,
      );

      expect(result.litersUsed, 0);
      expect(result.fuelCostVnd, 0);
    });

    test('tính tổng lộ phí theo hệ số tải trọng xe', () {
      const stations = [
        TollStation(
          name: 'Trạm A',
          routeName: 'QL1A',
          latitude: 10.8,
          longitude: 106.7,
          baseFeeVnd: 35000,
        ),
        TollStation(
          name: 'Trạm B',
          routeName: 'CT HLD',
          latitude: 10.81,
          longitude: 106.8,
          baseFeeVnd: 45000,
        ),
      ];

      final total = CostCalculatorService.calculateTotalTollFee(
        stations: stations,
        vehicleTollMultiplier: 1.4,
      );

      expect(total, 49000 + 63000);
    });
  });
}
