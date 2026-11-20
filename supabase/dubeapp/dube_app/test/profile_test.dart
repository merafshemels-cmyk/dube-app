import 'package:dube_app/main.dart';
import 'package:dube_app/services/account_deletion_service.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const baseUser = AppUser(
    id: 'u1',
    fullName: 'Abebe Kebede',
    phone: '251911111111',
    role: AppRole.customer,
  );

  AccountDeletionService deletionService() => AccountDeletionService(
        SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  Widget harness({
    AppUser user = baseUser,
    Future<AppUser> Function(String fullName)? onProfileUpdated,
    Future<void> Function()? onLogout,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ProfileView(
          user: user,
          translate: (key) => key,
          onLogout: onLogout ?? () async {},
          accountDeletionService: deletionService(),
          onProfileUpdated:
              onProfileUpdated ?? (name) async => user,
        ),
      ),
    );
  }

  group('profile loading', () {
    testWidgets('shows name, formatted phone, and account information',
        (tester) async {
      await tester.pumpWidget(harness());

      expect(find.text('Abebe Kebede'), findsOneWidget);
      expect(find.text('+251911111111'), findsNWidgets(2));
      expect(find.text('Account information'), findsOneWidget);
      expect(find.text('Account type'), findsOneWidget);
      expect(find.text('Customer'), findsOneWidget);
      expect(find.text('Phone number'), findsOneWidget);
    });

    testWidgets('shows the shopper account type for a shopper',
        (tester) async {
      await tester.pumpWidget(
        harness(
          user: const AppUser(
            id: 'u2',
            fullName: 'Chaltu',
            phone: '251911111112',
            role: AppRole.shopper,
          ),
        ),
      );

      expect(find.text('Chaltu'), findsOneWidget);
      expect(find.text('Shopper'), findsOneWidget);
    });
  });

  group('profile editing', () {
    testWidgets('saves an edited name and reflects it immediately',
        (tester) async {
      String? savedName;
      var displayedName = 'Abebe Kebede';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ProfileView(
                user: AppUser(
                  id: 'u1',
                  fullName: displayedName,
                  phone: '251911111111',
                  role: AppRole.customer,
                ),
                translate: (key) => key,
                onLogout: () async {},
                accountDeletionService: deletionService(),
                onProfileUpdated: (name) async {
                  savedName = name;
                  setState(() => displayedName = name);
                  return AppUser(
                    id: 'u1',
                    fullName: name,
                    phone: '251911111111',
                    role: AppRole.customer,
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Kebede New');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedName, 'Kebede New');
      expect(find.text('Kebede New'), findsOneWidget);
      expect(find.text('Profile updated'), findsOneWidget);
    });

    testWidgets('rejects an empty name without saving', (tester) async {
      String? savedName;

      await tester.pumpWidget(
        harness(onProfileUpdated: (name) async {
          savedName = name;
          return baseUser;
        }),
      );

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedName, isNull);
      expect(find.text('Profile updated'), findsNothing);
    });

    testWidgets('cancelling the editor saves nothing', (tester) async {
      String? savedName;

      await tester.pumpWidget(
        harness(onProfileUpdated: (name) async {
          savedName = name;
          return baseUser;
        }),
      );

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Should Not Save');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(savedName, isNull);
    });
  });

  group('logout', () {
    testWidgets('calls onLogout when Log Out is pressed', (tester) async {
      var loggedOut = false;

      await tester.pumpWidget(
        harness(onLogout: () async {
          loggedOut = true;
        }),
      );

      await tester.tap(find.text('Log Out'));
      await tester.pumpAndSettle();

      expect(loggedOut, isTrue);
    });
  });

  group('phone protection', () {
    testWidgets('phone is displayed read-only and is never an editable field',
        (tester) async {
      await tester.pumpWidget(harness());

      expect(find.text('+251911111111'), findsNWidgets(2));
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('cannot be changed'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Abebe Kebede',
          reason: 'the only editable field is the name, never the phone');
    });
  });

  group('AuthService.updateProfile', () {
    AuthService service() => AuthService(
          SupabaseClient(
            'https://example.supabase.co',
            'anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

    test('rejects an empty name without any network call', () async {
      await expectLater(
        service().updateProfile(fullName: '   '),
        throwsA(isA<AuthException>()),
      );
    });

    test('rejects updates when there is no signed-in session', () async {
      await expectLater(
        service().updateProfile(fullName: 'New Name'),
        throwsA(isA<AuthException>()),
      );
    });
  });
}
