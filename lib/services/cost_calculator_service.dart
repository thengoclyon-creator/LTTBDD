import '../core/constants/app_constants.dart';
import '../models/toll_station.dart';
import '../models/vehicle.dart';

class FuelCostBreakdown {
  final double distanceKm;
  final double consumptionPer100Km;
  final double fuelPricePerLiter;
  final double litersUsed;
  final double fuelCostVnd;

  const FuelCostBreakdown({
    required this.distanceKm,
    required this.consumptionPer100Km,
    required this.fuelPricePerLiter,
    required this.litersUsed,
    required this.fuelCostVnd,
  });
}

class CostCalculatorService {
  static double defaultPriceForFuelType(FuelType fuelType) {
    return fuelType == FuelType.diesel
        ? AppConstants.defaultDieselPriceVnd
        : AppConstants.defaultGasolinePriceVnd;
  }

  /// Công thức: Lít = (Quãng đường * Định mức L/100km) / 100
  /// Chi phí xăng/dầu = Lít * Đơn giá (VNĐ/lít)
  static FuelCostBreakdown calculateFuelCost({
    required double distanceKm,
    required double consumptionPer100Km,
    required double fuelPricePerLiter,
  }) {
    final safeDistance = distanceKm < 0 ? 0.0 : distanceKm;
    final safeRate = consumptionPer100Km < 0 ? 0.0 : consumptionPer100Km;
    final safePrice = fuelPricePerLiter < 0 ? 0.0 : fuelPricePerLiter;

    final liters = (safeDistance * safeRate) / 100.0;
    final cost = liters * safePrice;

    return FuelCostBreakdown(
      distanceKm: safeDistance,
      consumptionPer100Km: safeRate,
      fuelPricePerLiter: safePrice,
      litersUsed: liters,
      fuelCostVnd: cost,
    );
  }

  static double calculateTotalTollFee({
    required List<TollStation> stations,
    required double vehicleTollMultiplier,
  }) {
    return stations.fold<double>(
      0,
      (sum, station) => sum + station.feeForMultiplier(vehicleTollMultiplier),
    );
  }
}
