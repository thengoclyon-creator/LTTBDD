import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final NumberFormat _currencyFormatter = NumberFormat('#,##0', 'vi_VN');
  static final DateFormat _dateTimeFormatter = DateFormat('dd/MM/yyyy HH:mm');
  static final DateFormat _dateFormatter = DateFormat('dd/MM/yyyy');

  static String vnd(num amount) => '${_currencyFormatter.format(amount.round())} đ';

  static String compactVnd(num amount) {
    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(1)}tr';
    }
    if (amount >= 1000) {
      return '${(amount / 1000).toStringAsFixed(0)}k';
    }
    return '${amount.round()}đ';
  }

  static String km(double distanceKm) => '${distanceKm.toStringAsFixed(1)} km';

  static String liters(double liters) => '${liters.toStringAsFixed(2)} L';

  static String durationMinutes(double minutes) {
    final total = minutes.round();
    if (total < 60) return '$total phút';
    final hours = total ~/ 60;
    final mins = total % 60;
    return mins == 0 ? '${hours}g' : '${hours}g ${mins}p';
  }

  static String dateTime(DateTime dt) => _dateTimeFormatter.format(dt);

  static String date(DateTime dt) => _dateFormatter.format(dt);
}
