import 'package:intl/intl.dart';

import 'ethiopian_calendar.dart';

/// Number / date formatting for Dube.
///
/// All money is Ethiopian Birr. Amounts are stored as `double` and displayed
/// with `ETB` plus thousands separators, e.g. `ETB 12,500.00`. Numbers >= 1000
/// drop the decimals for readability (`ETB 12,500`), small amounts keep them.
///
/// Credit dates are shown in the Ethiopian calendar with Amharic month names
/// (e.g. `ነሐሴ 7, 2018 ዓ.ም`); stored values stay Gregorian.
abstract final class DubeFormat {
  static final NumberFormat _money = NumberFormat("#,##0.##");
  static final NumberFormat _money2 = NumberFormat("#,##0.00");
  static final NumberFormat _compact = NumberFormat.compact();
  static final DateFormat _time = DateFormat('h:mm a');

  /// `ETB 1,234` / `ETB 45.50`.
  static String money(num amount) {
    final value = amount.toDouble();
    final rounded = value.roundToDouble();
    final isWhole = (value - rounded).abs() < 0.005;
    final digits = isWhole ? _money.format(rounded) : _money2.format(value);
    return 'ETB $digits';
  }

  /// Bare number with thousands separators: `1,234`.
  static String number(num value) => _money.format(value);

  /// Compact label for charts/thumbnails: `1.2K`.
  static String compact(num value) => _compact.format(value);

  /// `ነሐሴ 7, 2018 ዓ.ም` (Ethiopian calendar, local date).
  static String date(DateTime value) =>
      EthiopianDate.fromGregorian(value.toLocal()).format();

  /// `ነሐሴ 7, 2018 ዓ.ም · 2:30 PM`
  static String dateTime(DateTime value) {
    final local = value.toLocal();
    return '${EthiopianDate.fromGregorian(local).format()} · '
        '${_time.format(local)}';
  }

  /// `2:30 PM`
  static String time(DateTime value) => _time.format(value.toLocal());

  /// Relative label: Today / Yesterday / Ethiopian date.
  static String relativeDate(DateTime value, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final local = value.toLocal();
    final day = DateTime(current.year, current.month, current.day);
    final target = DateTime(local.year, local.month, local.day);
    final diff = day.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return date(local);
  }

  /// Formats a stored `251...` phone as `+251 91 234 5678` (loose, no length
  /// assumptions) or leaves an empty value as `No phone`.
  static String phone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 'No phone';
    if (digits.startsWith('251') && digits.length >= 12) {
      final body = digits.substring(3);
      final chunks = <String>[];
      for (var i = 0; i < body.length; i += 3) {
        chunks.add(body.substring(i, i + 3 > body.length ? body.length : i + 3));
      }
      return '+251 ${chunks.join(' ')}';
    }
    if (digits.length == 9 && digits.startsWith('9')) {
      return '+251 ${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
    }
    return '+$digits';
  }

  /// First initial(s): `Kebede Ali` -> `KA`.
  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    String firstChar(String part) =>
        String.fromCharCode(part.codeUnitAt(0));
    if (parts.length == 1) return firstChar(parts.first).toUpperCase();
    return '${firstChar(parts.first)}${firstChar(parts.last)}'
        .toUpperCase();
  }

  /// A short shop display name.
  static String shopName(String name) => name.trim().isEmpty ? 'My Shop' : name;
}