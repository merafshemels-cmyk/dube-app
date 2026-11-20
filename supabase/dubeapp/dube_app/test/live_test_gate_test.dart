import 'package:flutter_test/flutter_test.dart';

import 'live_test_gate.dart';

void main() {
  test('live test gate rejects the production project URL', () {
    expect(
      () => ensureSafeLiveTestTarget(productionSupabaseUrl),
      throwsStateError,
    );
  });

  test('live test gate rejects an empty URL', () {
    expect(() => ensureSafeLiveTestTarget(''), throwsStateError);
  });

  test('live test gate accepts a non-production URL', () {
    expect(
      () => ensureSafeLiveTestTarget('https://dev.example.supabase.co'),
      returnsNormally,
    );
  });
}