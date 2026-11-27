import 'dart:convert';
import 'dart:io';

import 'package:dube_app/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Minimal local stand-in for the `password-reset` Edge Function.
///
/// FunctionsClient posts to `/functions/v1/password-reset`; responding from a
/// loopback HttpServer exercises the real client parsing and error handling
/// without touching the deployed Supabase project.
class _Reply {
  const _Reply(this.status, this.body);

  final int status;
  final Object body;
}

class _FunctionHarness {
  HttpServer? _server;
  SupabaseClient? _client;

  final List<Map<String, dynamic>> requests = <Map<String, dynamic>>[];
  _Reply reply = const _Reply(200, <String, dynamic>{'ok': true});

  Future<AuthService> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      if (raw.isNotEmpty) {
        requests.add(jsonDecode(raw) as Map<String, dynamic>);
      }
      final response = request.response
        ..statusCode = reply.status
        ..headers.contentType = ContentType.json;
      response.write(reply.body is String ? reply.body : jsonEncode(reply.body));
      await response.close();
    });

    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    _client = client;
    return AuthService(client);
  }

  Future<void> close() async {
    await _server?.close(force: true);
    await _client?.dispose();
  }
}

Matcher _resetError(String code) => isA<PasswordResetException>()
    .having((error) => error.code, 'code', code);

void main() {
  late _FunctionHarness harness;
  late AuthService service;

  setUp(() async {
    harness = _FunctionHarness();
    service = await harness.start();
  });

  tearDown(() async {
    await harness.close();
  });

  test('sendPasswordResetCode posts a normalized phone number', () async {
    await service.sendPasswordResetCode('0912345678');

    expect(harness.requests, hasLength(1));
    expect(harness.requests.single['action'], 'send');
    expect(harness.requests.single['phone'], '+251912345678');
  });

  test('confirmPasswordReset posts the code and new password', () async {
    await service.confirmPasswordReset(
      phone: '0912345678',
      code: '123456',
      newPassword: '654321',
    );

    expect(harness.requests, hasLength(1));
    expect(harness.requests.single, <String, dynamic>{
      'action': 'confirm',
      'phone': '+251912345678',
      'code': '123456',
      'new_password': '654321',
    });
  });

  test('maps a non-2xx function error to its machine code', () async {
    harness.reply = const _Reply(404, <String, dynamic>{
      'ok': false,
      'code': 'TELEGRAM_NOT_LINKED',
      'message': 'Link your Telegram chat first.',
    });

    late PasswordResetException error;
    try {
      await service.sendPasswordResetCode('0912345678');
      fail('Expected PasswordResetException');
    } on PasswordResetException catch (caught) {
      error = caught;
    }

    expect(error, _resetError('TELEGRAM_NOT_LINKED'));
    expect(error.message, 'Link your Telegram chat first.');
  });

  test('maps a 200 response with ok:false to an error', () async {
    harness.reply = const _Reply(200, <String, dynamic>{
      'ok': false,
      'code': 'OTP_COOLDOWN',
      'message': 'Please wait a minute.',
    });

    await expectLater(
      service.sendPasswordResetCode('0912345678'),
      throwsA(_resetError('OTP_COOLDOWN')),
    );
  });

  test('validates phone, code and new password before any network call',
      () async {
    await expectLater(
      service.sendPasswordResetCode('12345'),
      throwsA(_resetError('INVALID_PHONE')),
    );
    await expectLater(
      service.confirmPasswordReset(
        phone: '0912345678',
        code: '12',
        newPassword: '654321',
      ),
      throwsA(_resetError('INVALID_CODE')),
    );
    await expectLater(
      service.confirmPasswordReset(
        phone: '0912345678',
        code: '123456',
        newPassword: '12ab34',
      ),
      throwsA(_resetError('INVALID_PASSWORD')),
    );

    expect(harness.requests, isEmpty);
  });

  test('maps a transport failure to OFFLINE', () async {
    // Bind then close so the port is definitely refused.
    final closed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();

    final client = SupabaseClient(
      'http://127.0.0.1:$port',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    await expectLater(
      AuthService(client).sendPasswordResetCode('0912345678'),
      throwsA(_resetError('OFFLINE')),
    );
  });
}
