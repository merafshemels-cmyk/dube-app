import 'package:dube_app/theme/ethiopian_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fromGregorian', () {
    test('Gregorian new-year anchors map to Ethiopian Meskerem 1', () {
      expect(EthiopianDate.fromGregorian(DateTime(2025, 9, 11)).year, 2018);
      expect(EthiopianDate.fromGregorian(DateTime(2025, 9, 11)).month, 1);
      expect(EthiopianDate.fromGregorian(DateTime(2025, 9, 11)).day, 1);

      expect(EthiopianDate.fromGregorian(DateTime(2024, 9, 11)).year, 2017);
      expect(EthiopianDate.fromGregorian(DateTime(2023, 9, 12)).year, 2016);
      expect(EthiopianDate.fromGregorian(DateTime(2023, 9, 12)).day, 1);
    });

    test('the day before the new year is Pagume', () {
      final eth = EthiopianDate.fromGregorian(DateTime(2023, 9, 11));
      expect(eth.year, 2015);
      expect(eth.month, 13);
      expect(eth.day, 6);
    });

    test('mid-year Gregorian dates convert correctly', () {
      final eth = EthiopianDate.fromGregorian(DateTime(2026, 8, 13));
      expect(eth.year, 2018);
      expect(eth.month, 12);
      expect(eth.day, 7);
      expect(eth.monthName, 'ነሐሴ');
    });

    test('an Ethiopian leap year ends on Pagume 6', () {
      expect(EthiopianDate.fromGregorian(DateTime(2026, 9, 6)).month, 13);
      expect(EthiopianDate.fromGregorian(DateTime(2026, 9, 6)).day, 1);
      final lastDay = EthiopianDate.fromGregorian(DateTime(2027, 9, 11));
      expect(lastDay.year, 2019);
      expect(lastDay.month, 13);
      expect(lastDay.day, 6);
    });
  });

  group('format', () {
    test('renders Amharic month, day, year and era', () {
      final eth = EthiopianDate.fromGregorian(DateTime(2026, 8, 13));
      expect(eth.format(), 'ነሐሴ 7, 2018 ዓ.ም');
    });

    test('has thirteen month names', () {
      expect(EthiopianDate.monthNames, hasLength(13));
      expect(EthiopianDate.monthNames.first, 'መስከረም');
      expect(EthiopianDate.monthNames.last, 'ጳጉሜን');
    });
  });
}
