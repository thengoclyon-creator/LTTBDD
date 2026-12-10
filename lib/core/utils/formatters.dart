import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final NumberFormat _currencyFormatter = NumberFormat('#,##0', 'vi_VN');
  static final DateFormat _dateTimeFormatter = DateFormat('dd/MM/yyyy HH:mm');
  static final DateFormat _dateFormatter = DateFormat('dd/MM/yyyy');
  static final DateFormat _timeFormatter = DateFormat('HH:mm');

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

  static String km(double distanceKm) =>
      '${distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km';

  static String liters(double liters) =>
      '${liters.toStringAsFixed(2).replaceAll('.', ',')} L';

  static String durationMinutes(double minutes) {
    final total = minutes.round();
    if (total < 60) return '$total phút';
    final hours = total ~/ 60;
    final mins = total % 60;
    return mins == 0 ? '${hours}g' : '${hours}g ${mins}p';
  }

  static String dateTime(DateTime dt) => _dateTimeFormatter.format(dt);

  static String date(DateTime dt) => _dateFormatter.format(dt);

  static String time(DateTime dt) => _timeFormatter.format(dt);

  static String weekdayUpper(DateTime dt) {
    const names = {
      DateTime.monday: 'THỨ HAI',
      DateTime.tuesday: 'THỨ BA',
      DateTime.wednesday: 'THỨ TƯ',
      DateTime.thursday: 'THỨ NĂM',
      DateTime.friday: 'THỨ SÁU',
      DateTime.saturday: 'THỨ BẢY',
      DateTime.sunday: 'CHỦ NHẬT',
    };
    return '${names[dt.weekday] ?? 'HÔM NAY'} · ${_dateFormatter.format(dt)}';
  }

  static String shortWeekdayDate(DateTime dt) {
    const names = {
      DateTime.monday: 'Thứ hai',
      DateTime.tuesday: 'Thứ ba',
      DateTime.wednesday: 'Thứ tư',
      DateTime.thursday: 'Thứ năm',
      DateTime.friday: 'Thứ sáu',
      DateTime.saturday: 'Thứ bảy',
      DateTime.sunday: 'Chủ nhật',
    };
    final dayMonth = DateFormat('dd/MM').format(dt);
    return '${names[dt.weekday] ?? 'Hôm nay'}, $dayMonth';
  }
}
