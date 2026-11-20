import 'dart:math' as math;

import '../services/auth_service.dart';
import '../services/transaction_service.dart';
import '../theme/dube_formats.dart';
import 'local_payment.dart';

/// The kind of statement a shopkeeper can send to a customer.
enum StatementKind { balanceSummary, fullStatement }

/// The character set an SMS body would be transmitted in.
///
/// GSM-7 messages use the 160-character segment budget; anything outside the
/// GSM-7 alphabet (for example Amharic text) falls back to the 70-character
/// UCS-2 budget.
enum SmsCharset { gsm7, unicode }

/// An estimate of how many SMS segments a message needs, so a long statement
/// can warn the shopkeeper before the composer opens instead of silently
/// being truncated.
class SmsEstimate {
  const SmsEstimate({required this.length, required this.charset});

  /// The effective message length against the segment budget (GSM-7 extension
  /// characters count double).
  final int length;

  final SmsCharset charset;

  static const int gsm7SegmentSize = 160;
  static const int unicodeSegmentSize = 70;

  int get segmentSize =>
      charset == SmsCharset.gsm7 ? gsm7SegmentSize : unicodeSegmentSize;

  /// Number of SMS segments the message spans (never fewer than one).
  int get segmentCount => math.max(1, (length / segmentSize).ceil());

  /// True when the message spans more than one SMS segment.
  bool get isLong => segmentCount > 1;
}

/// A ready-to-review customer statement, built from the customer's actual
/// records with the centralized balance formula.
class CustomerStatement {
  const CustomerStatement({
    required this.kind,
    required this.text,
    required this.smsEstimate,
    required this.recipient,
  });

  final StatementKind kind;
  final String text;
  final SmsEstimate smsEstimate;

  /// Normalized `251...` recipient, or '' when the customer has no usable
  /// phone number.
  final String recipient;

  bool get isLong => smsEstimate.isLong;
  bool get hasRecipient => recipient.isNotEmpty;
}

/// Builds SMS-ready statements (balance summary or full statement) from an
/// existing [ShopCustomer] and its records.
///
/// The builder is a pure view model: it never touches the network and never
/// modifies transactions or payments. Totals come from the centralized
/// [CustomerBalance] ([ShopCustomer.balance]) so a statement can never
/// disagree with the balance shown in the app. Repeated purchases on
/// different dates stay separate — every transaction is listed.
class CustomerStatementBuilder {
  const CustomerStatementBuilder();

  /// The GSM-7 basic alphabet as code points (excluding the extension set,
  /// which is tracked separately because its characters count double).
  static final Set<int> _gsm7BasicCodes = () {
    final set = <int>{
      0x40, 0xA3, 0x24, 0xA5, 0xE8, 0xE9, 0xF9, 0xEC, 0xF2, 0xC7, // @ £ $ ¥ è é ù ì ò Ç
      0x0A, 0xD8, 0xF8, 0x0D, 0xC5, 0xE5, 0x0394, 0x5F, 0x03A6, 0x0393, // NL Ø ø CR Å å Δ _ Φ Γ
      0x039B, 0x03A9, 0x03A0, 0x03A8, 0x03A3, 0x0398, 0x039E, 0xC6, // Λ Ω Π Ψ Σ Θ Ξ Æ
      0xE6, 0xDF, 0xC9, 0x20, 0x21, 0x22, 0x23, 0xA4, 0x25, 0x26, // æ ß É SP ! " # ¤ % &
      0x27, 0x28, 0x29, 0x2A, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F, // ' ( ) * + , - . /
      0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F, 0xA1, 0xC4, 0xD6, 0xD1, // : ; < = > ? ¡ Ä Ö Ñ
      0xDC, 0xA7, 0xBF, 0xE4, 0xF6, 0xF1, 0xFC, 0xE0, // Ü § ¿ ä ö ñ ü à
    };
    for (var i = 0x30; i <= 0x39; i++) {
      set.add(i); // 0-9
    }
    for (var i = 0x41; i <= 0x5A; i++) {
      set.add(i); // A-Z
    }
    for (var i = 0x61; i <= 0x7A; i++) {
      set.add(i); // a-z
    }
    return set;
  }();

  /// GSM-7 extension characters: two-character-coded, so each counts twice
  /// against the 160-character budget.
  static const Set<int> _gsm7ExtCodes = {
    0x5E, 0x7B, 0x7D, 0x5C, 0x5B, 0x7E, 0x5D, 0x7C, 0x20AC,
  };

  /// Estimates how many SMS segments [text] needs.
  ///
  /// Messages containing any non-GSM-7 character (e.g. Amharic) are treated
  /// as UCS-2 and budgeted at 70 characters per segment.
  static SmsEstimate estimate(String text) {
    var gsmLength = 0;
    for (final unit in text.codeUnits) {
      if (_gsm7BasicCodes.contains(unit)) {
        gsmLength += 1;
      } else if (_gsm7ExtCodes.contains(unit)) {
        gsmLength += 2;
      } else {
        return SmsEstimate(length: text.length, charset: SmsCharset.unicode);
      }
    }
    return SmsEstimate(length: gsmLength, charset: SmsCharset.gsm7);
  }

  /// The normalized `251...` phone a statement would be sent to.
  ///
  /// Returns null when [phone] has no usable digit sequence (fewer than seven
  /// digits), so callers can block opening a composer with a bad recipient.
  static String? recipientFor(String phone) {
    final normalized = AuthService.normalizePhone(phone);
    if (normalized.length < 7) return null;
    return normalized;
  }

  /// Builds an `sms:` URI with the recipient pre-filled and [body] as the
  /// message.
  ///
  /// Query-parameter encoding preserves punctuation, line breaks, Amharic
  /// characters and currency values; the messaging app decodes them.
  static Uri smsUri(String phone, String body) {
    final recipient = recipientFor(phone) ?? '';
    return Uri(
      scheme: 'sms',
      path: recipient,
      queryParameters: <String, String>{'body': body},
    );
  }

  CustomerStatement build({
    required StatementKind kind,
    required String shopName,
    required ShopCustomer customer,
    required DateTime generatedAt,
  }) {
    final text = switch (kind) {
      StatementKind.balanceSummary => _balanceSummary(
          shopName: shopName,
          customer: customer,
          generatedAt: generatedAt,
        ),
      StatementKind.fullStatement => _fullStatement(
          shopName: shopName,
          customer: customer,
          generatedAt: generatedAt,
        ),
    };
    return CustomerStatement(
      kind: kind,
      text: text,
      smsEstimate: estimate(text),
      recipient: recipientFor(customer.phone) ?? '',
    );
  }

  String _balanceSummary({
    required String shopName,
    required ShopCustomer customer,
    required DateTime generatedAt,
  }) {
    final summary = customer.balance;
    final buffer = StringBuffer()
      ..writeln('DUBE - Balance Summary')
      ..writeln(_identity(shopName, customer.name, generatedAt))
      ..writeln()
      ..writeln('Total credit: ${DubeFormat.money(summary.totalCreditSales)}')
      ..writeln('Total payments: ${DubeFormat.money(summary.totalPayments)}')
      ..writeln('Outstanding balance: ${DubeFormat.money(summary.outstanding)}');
    return buffer.toString().trimRight();
  }

  String _fullStatement({
    required String shopName,
    required ShopCustomer customer,
    required DateTime generatedAt,
  }) {
    final summary = customer.balance;
    final buffer = StringBuffer()
      ..writeln('DUBE - Full Statement')
      ..writeln(_identity(shopName, customer.name, generatedAt));

    if (customer.transactions.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('SALES');
      for (final txn in customer.transactions) {
        buffer.writeln(_transactionLine(txn));
      }
    }

    if (customer.payments.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('PAYMENTS');
      for (final pay in customer.payments) {
        buffer.writeln(_paymentLine(pay));
      }
    }

    buffer
      ..writeln()
      ..writeln('Total credit: ${DubeFormat.money(summary.totalCreditSales)}')
      ..writeln('Total payments: ${DubeFormat.money(summary.totalPayments)}')
      ..writeln('Outstanding balance: ${DubeFormat.money(summary.outstanding)}');
    return buffer.toString().trimRight();
  }

  String _identity(
    String shopName,
    String customerName,
    DateTime generatedAt,
  ) {
    final buffer = StringBuffer();
    if (shopName.trim().isNotEmpty) buffer.writeln('Shop: ${shopName.trim()}');
    if (customerName.trim().isNotEmpty) {
      buffer.writeln('Customer: ${customerName.trim()}');
    }
    buffer.writeln('Date: ${_dateTime(generatedAt)}');
    return buffer.toString().trimRight();
  }

  String _transactionLine(TransactionRecord txn) {
    final product = txn.productName.trim();
    final parts = <String>[
      _dateTime(txn.createdAt),
      '${DubeFormat.number(txn.quantity)} x '
          '${DubeFormat.number(txn.unitPrice)} = '
          '${DubeFormat.money(txn.totalPrice)}',
    ];
    if (product.isNotEmpty) parts.insert(1, product);
    return parts.join(' ');
  }

  String _paymentLine(PaymentRecord pay) {
    final method =
        pay.paymentMethod == PaymentMethod.cash ? 'CASH' : 'OTHER';
    final notes = pay.notes?.trim();
    final parts = <String>[
      _dateTime(pay.createdAt),
      DubeFormat.money(pay.amount),
      method,
    ];
    if (notes != null && notes.isNotEmpty) parts.add('- $notes');
    return parts.join(' ');
  }

  /// `ነሐሴ 7, 2018 ዓ.ም 2:30 PM` — Ethiopian calendar dates with Amharic month
  /// names, so a statement body is transmitted as UCS-2.
  String _dateTime(DateTime value) =>
      '${DubeFormat.date(value)} ${DubeFormat.time(value)}';
}