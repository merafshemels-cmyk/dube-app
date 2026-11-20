/// Gregorian → Ethiopian (Amete Mihret) calendar conversion.
///
/// Dube shows credit dates in the Ethiopian calendar while every stored
/// timestamp and all date logic stays Gregorian; only the display is
/// translated. Months are rendered with their Amharic names, e.g.
/// `ነሐሴ 7, 2018 ዓ.ም`.
class EthiopianDate {
  const EthiopianDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  /// The thirteen Ethiopian months (twelve of 30 days plus ጳጉሜን).
  static const List<String> monthNames = [
    'መስከረም',
    'ጥቅምት',
    'ኅዳር',
    'ታኅሣሥ',
    'ጥር',
    'የካቲት',
    'መጋቢት',
    'ሚያዝያ',
    'ግንቦት',
    'ሰኔ',
    'ሐምሌ',
    'ነሐሴ',
    'ጳጉሜን',
  ];

  String get monthName => monthNames[month - 1];

  /// `ነሐሴ 7, 2018 ዓ.ም`
  String format() => '$monthName $day, $year ዓ.ም';

  /// Converts a Gregorian [date] (its calendar date, ignoring the time) to the
  /// equivalent Ethiopian calendar date.
  static EthiopianDate fromGregorian(DateTime date) {
    final jdn = _gregorianToJdn(date.year, date.month, date.day);
    const jdOffset = 1723856;
    final r = (jdn - jdOffset) % 1461;
    final n = (r % 365) + 365 * (r ~/ 1460);
    final year =
        4 * ((jdn - jdOffset) ~/ 1461) + (r ~/ 365) - (r ~/ 1460);
    final month = (n ~/ 30) + 1;
    final day = (n % 30) + 1;
    return EthiopianDate(year, month, day);
  }

  /// Julian Day Number for a Gregorian calendar date.
  static int _gregorianToJdn(int year, int month, int day) {
    final a = (14 - month) ~/ 12;
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    return day +
        (153 * m + 2) ~/ 5 +
        365 * y +
        y ~/ 4 -
        y ~/ 100 +
        y ~/ 400 -
        32045;
  }
}
