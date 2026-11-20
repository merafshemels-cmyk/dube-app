import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';

/// Splash shown while the persisted session is restored.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(gradient: DubeTheme.heroGradient),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),
              const DubeLogo(size: 64, dark: true),
              const SizedBox(height: DubeSpace.s24),
              Text(
                s.tr('splashTagline'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFFC6D5EC),
                  height: 1.5,
                ),
              ),
              const Spacer(flex: 3),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: DubeSpace.s16),
              Text(
                'dube',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 4,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: DubeSpace.s40),
            ],
          ),
        ),
      ),
    );
  }
}