import 'package:intl/intl.dart';

/// Display formatting in one place so every screen shows prices, dates and
/// durations the same way.
abstract final class Format {
  static final _price = NumberFormat.currency(
    locale: 'en_IN',
    symbol: 'Rs. ',
    decimalDigits: 0,
  );
  static final _day = DateFormat('EEE, d MMM');
  static final _dayLong = DateFormat('EEEE, d MMMM y');
  static final _time = DateFormat.jm();
  static final _timestamp = DateFormat('d MMM, h:mm a');

  static String price(double amount) => _price.format(amount);

  static String duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours h' : '$hours h $rest min';
  }

  static String day(DateTime date) => _day.format(date.toLocal());
  static String dayLong(DateTime date) => _dayLong.format(date.toLocal());
  static String time(DateTime date) => _time.format(date.toLocal());
  static String timestamp(DateTime date) => _timestamp.format(date.toLocal());

  static String timeRange(DateTime start, DateTime end) =>
      '${time(start)} – ${time(end)}';

  static String distance(double km) =>
      km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
}
