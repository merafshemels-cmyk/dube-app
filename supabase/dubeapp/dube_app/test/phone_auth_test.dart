import 'package:dube_app/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthService.normalizePhone', () {
    final cases = <String, String>{
      '0912345678': '251912345678',
      '0712345678': '251712345678',
      '912345678': '251912345678',
      '712345678': '251712345678',
      '+251 912 345 678': '251912345678',
      '251912345678': '251912345678',
      '00251912345678': '251912345678',
      '09-12-34-56-78': '251912345678',
      '(091) 234-5678': '251912345678',
    };

    cases.forEach((input, expected) {
      test('normalizes "$input" to $expected', () {
        expect(AuthService.normalizePhone(input), expected);
      });
    });

    test('leaves unrecognized input as bare digits', () {
      expect(AuthService.normalizePhone('25181111111'), '25181111111');
      expect(AuthService.normalizePhone('12345'), '12345');
      expect(AuthService.normalizePhone(''), '');
    });
  });

  group('AuthService.isValidPhone', () {
    test('accepts valid Ethiopian mobile numbers in any common format', () {
      const valid = <String>[
        '0912345678',
        '0712345678',
        '912345678',
        '712345678',
        '+251912345678',
        '251912345678',
        '00251912345678',
        '09 12 34 56 78',
      ];
      for (final phone in valid) {
        expect(AuthService.isValidPhone(phone), isTrue, reason: phone);
      }
    });

    test('rejects incomplete or non-mobile numbers', () {
      const invalid = <String>[
        '',
        '123456',
        '25181111111',
        '25191234567899',
        'abc',
        '0912 34 5',
      ];
      for (final phone in invalid) {
        expect(AuthService.isValidPhone(phone), isFalse, reason: phone);
      }
    });
  });

  group('AuthService.toE164', () {
    test('converts a phone number to E.164 for the phone provider', () {
      expect(AuthService.toE164('0912345678'), '+251912345678');
      expect(AuthService.toE164('+251 712 345 678'), '+251712345678');
      expect(AuthService.toE164('251912345678'), '+251912345678');
    });

    test('leaves empty/unrecognized input without a leading plus', () {
      expect(AuthService.toE164(''), '');
    });
  });
}