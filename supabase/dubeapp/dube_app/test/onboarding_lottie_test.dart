import 'package:dube_app/screens/onboarding/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const assets = [
    'assets/animations/welcome.json',
    'assets/animations/give_credit.json',
    'assets/animations/record_payment.json',
    'assets/animations/dashboard.json',
  ];

  for (final path in assets) {
    test('$path loads as a renderable Lottie composition', () async {
      final composition = await AssetLottie(path).load();
      expect(composition, isNotNull);
      expect(composition.duration, greaterThan(Duration.zero));
      expect(composition.bounds.width, greaterThan(0));
      expect(composition.bounds.height, greaterThan(0));
    });
  }

  testWidgets('onboarding renders Lottie slides and can be completed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var finished = 0;
    await tester.pumpWidget(MediaQuery(
      // Holds each illustration on a static frame so the test can settle.
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(
        home: OnboardingScreen(onFinished: () => finished++),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to dube'), findsOneWidget);
    expect(find.byType(Lottie), findsWidgets);
    expect(find.text('Skip'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Your shop, at a glance'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(finished, 1);
  });
}
