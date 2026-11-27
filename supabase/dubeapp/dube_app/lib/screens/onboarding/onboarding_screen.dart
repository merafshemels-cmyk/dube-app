import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../l10n/dube_language.dart';
import '../../l10n/dube_locale.dart';
import '../../services/onboarding_prefs.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';

/// Four-slide animated introduction shown once on first launch.
///
/// Every slide pairs a tiny local Lottie illustration (shape layers only, no
/// images or fonts) with native Flutter motion: staggered copy, count-up
/// figures and page transitions. Animations only run on the visible slide and
/// are held on a representative frame when the OS "reduce motion" setting is
/// enabled, so the flow stays cheap on low-end devices.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinished});

  /// Called after the intro is dismissed (and the flag has been persisted).
  final VoidCallback onFinished;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const int slideCount = 4;

  final PageController _pageController = PageController();
  int _page = 0;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _pageController.addListener(_onPageChanged);
  }

  @override
  void dispose() {
    _pageController.removeListener(_onPageChanged);
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged() {
    final page = _pageController.page;
    if (page == null) return;
    final rounded = page.round();
    if (rounded >= 0 && rounded < slideCount && rounded != _page) {
      setState(() => _page = rounded);
    }
  }

  void _goTo(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  void _next() {
    if (_page >= slideCount - 1) {
      _finish();
    } else {
      _goTo(_page + 1);
    }
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    await OnboardingPrefs.setCompleted();
    if (mounted) widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final reduced = MediaQuery.of(context).disableAnimations;
    final titles = [
      s.tr('onboardingWelcomeTitle'),
      s.tr('onboardingCreditTitle'),
      s.tr('onboardingPaymentTitle'),
      s.tr('onboardingDashboardTitle'),
    ];
    final bodies = [
      s.tr('onboardingWelcomeBody'),
      s.tr('onboardingCreditBody'),
      s.tr('onboardingPaymentBody'),
      s.tr('onboardingDashboardBody'),
    ];

    return Scaffold(
      backgroundColor: DubeColors.navyDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Navy covers the whole screen — edge to edge, top to bottom.
          // The illustration and copy are layered on top of it.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: DubeTheme.heroGradient),
            ),
          ),
          const Positioned.fill(child: _BackdropGlow()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DubeSpace.s20, DubeSpace.s8, DubeSpace.s12, DubeSpace.s4,
                  ),
                  child: Row(
                    children: [
                      _FadeInLogo(
                        active: _page == 0,
                        reduced: reduced,
                        size: 30,
                        dark: true,
                      ),
                      const Spacer(),
                      // Compact language menu for the introduction, so the
                      // slides can be read in Amharic before sign-up.
                      const _OnboardingLanguageMenu(),
                      const SizedBox(width: DubeSpace.s8),
                      if (_page < slideCount - 1)
                        TextButton(
                          onPressed: _finish,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white.withValues(alpha: 0.82),
                          ),
                          child: Text(s.tr('onboardingSkip')),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: slideCount,
                    physics: const BouncingScrollPhysics(),
                    itemBuilder: (context, index) => _OnboardingPage(
                      index: index,
                      active: index == _page,
                      reduced: reduced,
                      title: titles[index],
                      body: bodies[index],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DubeSpace.s20, DubeSpace.s4, DubeSpace.s20, DubeSpace.s16,
                  ),
                  child: Column(
                    children: [
                      _PageDots(
                        count: slideCount,
                        current: _page,
                        reduced: reduced,
                      ),
                      const SizedBox(height: DubeSpace.s16),
                      Row(
                        children: [
                          if (_page > 0)
                            SizedBox(
                              width: 100,
                              child: OutlinedButton(
                                onPressed: () => _goTo(_page - 1),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  // Override the app theme's white background,
                                  // otherwise this is white text on a white card.
                                  backgroundColor: Colors.transparent,
                                  side: const BorderSide(
                                    color: Colors.white54,
                                    width: 1.5,
                                  ),
                                  minimumSize: const Size.fromHeight(50),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      DubeSpace.s14,
                                    ),
                                  ),
                                ),
                                child: Text(s.tr('onboardingBack')),
                              ),
                            ),
                          const Spacer(),
                          SizedBox(
                            width: 170,
                            child: DubePrimaryButton(
                              label: _page == slideCount - 1
                                  ? s.tr('onboardingGetStarted')
                                  : s.tr('onboardingNext'),
                              onPressed: _next,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Top-right language menu for the introduction slides.
///
/// Renders nothing when there is no [DubeLocaleScope] (isolated widget tests),
/// matching the behaviour of the app's other language controls.
class _OnboardingLanguageMenu extends StatelessWidget {
  const _OnboardingLanguageMenu();

  @override
  Widget build(BuildContext context) {
    final controller = DubeLocaleScope.maybeControllerOf(context);
    if (controller == null) return const SizedBox.shrink();

    return PopupMenuButton<DubeLanguage>(
      tooltip: controller.language.label,
      color: DubeColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DubeSpace.s12),
      ),
      onSelected: (language) => controller.setLanguage(language),
      itemBuilder: (context) => [
        for (final language in DubeLanguage.values)
          PopupMenuItem<DubeLanguage>(
            value: language,
            child: Row(
              children: [
                Text(
                  language.label,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: DubeColors.ink,
                  ),
                ),
                const Spacer(),
                if (language == controller.language)
                  const Icon(Icons.check, size: 18, color: DubeColors.blue),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s10,
          vertical: DubeSpace.s6,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(DubeSpace.s24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.language, size: 16, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              controller.language.label,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 16, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

/// One page: the animated illustration above, localized copy below.
class _OnboardingPage extends StatefulWidget {
  const _OnboardingPage({
    required this.index,
    required this.active,
    required this.reduced,
    required this.title,
    required this.body,
  });

  final int index;
  final bool active;
  final bool reduced;
  final String title;
  final String body;

  @override
  State<_OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<_OnboardingPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  late final Animation<double> _popScale;
  late final Animation<double> _slipTravel;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      // Page 4 shares the dashboard Lottie's 3-second timeline
      // (120 frames at 40 fps) so the metric numbers fade in together
      // with the blank cards they are written on.
      duration: widget.index == 3
          ? const Duration(seconds: 3)
          : const Duration(milliseconds: 900),
    );
    // The figures arrive like a notification: a short delay, then a springy
    // drop-and-pop from above the illustration.
    _fade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.2, 0.48, curve: Curves.easeOut),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.55),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.7, curve: Curves.easeOutBack),
    ));
    _popScale = Tween<double>(begin: 0.78, end: 1).animate(CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.7, curve: Curves.easeOutBack),
    ));
    // Slide 2's Lottie credit slip travels from y=430 to y=228 in the 300x300
    // scene during its first 26 frames (~0.87s at 30fps). Move the written
    // figures by the same amount so they stay glued to the slip as it arrives.
    _slipTravel = Tween<double>(begin: 202, end: 0).animate(CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.96, curve: Curves.easeInOut),
    ));
    if (widget.reduced) {
      _controller.value = 1;
    } else if (widget.active) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _OnboardingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      if (widget.reduced) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = DubeLocaleScope.stringsOf(context);

    // Every slide keeps the heading below the art so it never sits on the
    // shopkeeper or the animated cards.
    final copy = Padding(
      padding: const EdgeInsets.fromLTRB(
        DubeSpace.s20, DubeSpace.s4, DubeSpace.s20, DubeSpace.s8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              height: 1.15,
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: widget.index == 0 ? 34 : 23,
            ),
          ),
          const SizedBox(height: DubeSpace.s6),
          Text(
            widget.body,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.94),
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          // The full privacy notice lives on the final slide, where the user
          // sees it just before tapping "Get started".
          if (widget.index == 3) ...[
            const SizedBox(height: DubeSpace.s8),
            _PrivacyNote(
              title: s.tr('onboardingPrivacyTitle'),
              body: s.tr('onboardingPrivacyBody'),
            ),
          ],
        ],
      ),
    );

    final art = Expanded(
      child: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 300,
            height: 300,
            child: Stack(
              // Clip overlays to the 300x300 scene while the credit slip
              // travels in from below, so its figures never escape the art.
              clipBehavior: Clip.hardEdge,
              children: [
                _Illustration(
                  index: widget.index,
                  active: widget.active,
                  reduced: widget.reduced,
                ),
                // Page 4 only: write the numbers onto the three blank cards
                // that live in the Lottie scene behind the chart. Drawing them
                // above the Lottie keeps the text crisp and readable.
                if (widget.index == 3)
                  Positioned.fill(
                    child: _DashboardMetrics(controller: _controller),
                  ),
                if (widget.index == 0)
                  // Three separate notification cards popping in at the top.
                  Positioned(
                    left: 2,
                    right: 2,
                    top: 2,
                    child: Row(
                      children: [
                        _popCard(0, Icons.account_balance_wallet_outlined,
                            s.tr('creditSales'), DubeColors.blue,
                            const Offset(1.1, 0.5)),
                        const SizedBox(width: 3),
                        _popCard(1, Icons.payments_outlined,
                            s.tr('paymentsReceived'), DubeColors.green,
                            const Offset(0, 0.7)),
                        const SizedBox(width: 3),
                        _popCard(2, Icons.insights_outlined,
                            s.tr('reportsTitle'), DubeColors.orange,
                            const Offset(-1.1, 0.5)),
                      ],
                    ),
                  )
                else if (widget.index == 1)
                  // Give Credit: the white slip and the figures written on it
                  // live in ONE translating widget. Because the card and its
                  // numbers are children of the same Transform, they move as a
                  // single object and can never separate while it slides in.
                  Positioned(
                    left: 68,
                    top: 188,
                    width: 164,
                    height: 80,
                    child: AnimatedBuilder(
                      animation: _slipTravel,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(0, _slipTravel.value),
                        child: child,
                      ),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                        decoration: BoxDecoration(
                          color: DubeColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: DubeColors.outline,
                            width: 2,
                          ),
                        ),
                        child: _SlideDetails(
                          index: widget.index,
                          active: widget.active,
                          reduced: widget.reduced,
                        ),
                      ),
                    ),
                  )
                else if (widget.index == 2)
                  // Notification-style pop above the illustration, so the
                  // shopkeeper and the money stay unobstructed.
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 2,
                    child: ScaleTransition(
                      scale: _popScale,
                      alignment: Alignment.topCenter,
                      child: FadeTransition(
                        opacity: _fade,
                        child: SlideTransition(
                          position: _slide,
                          child: Container(
                            padding:
                                const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            decoration: BoxDecoration(
                              color:
                                  DubeColors.surface.withValues(alpha: 0.96),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: DubeColors.shadow,
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: _SlideDetails(
                              index: widget.index,
                              active: widget.active,
                              reduced: widget.reduced,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    // Pull the copy up into the space below the illustration so the message
    // reads directly under the shopkeeper. The last slide keeps a smaller
    // lift because its privacy notice makes the block much taller.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        art,
        Transform.translate(
          offset: Offset(0, widget.index == 3 ? -16 : -56),
          child: copy,
        ),
      ],
    );
  }

  Widget _popCard(
    int i,
    IconData icon,
    String label,
    Color color,
    Offset from,
  ) =>
      Expanded(
        child: _PopIn(
          start: 0.08 + i * 0.1,
          from: from,
          active: widget.active,
          reduced: widget.reduced,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            decoration: BoxDecoration(
              color: DubeColors.surface.withValues(alpha: 0.98),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: DubeColors.shadow,
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24, color: color),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: DubeColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Compact privacy notice shown on the last introduction slide.
class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s12,
          vertical: DubeSpace.s10,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.privacy_tip_outlined,
                  size: 14,
                  color: Colors.white70,
                ),
                const SizedBox(width: DubeSpace.s6),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: DubeSpace.s6),
            Text(
              body,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                height: 1.35,
                color: DubeColors.onNavy.withValues(alpha: 0.86),
              ),
            ),
          ],
        ),
      );
}

/// A small card that springs down into place like a phone notification.
class _PopIn extends StatefulWidget {
  const _PopIn({
    required this.start,
    required this.from,
    required this.active,
    required this.reduced,
    required this.child,
  });

  final double start;
  final Offset from;
  final bool active;
  final bool reduced;
  final Widget child;

  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    final end = (widget.start + 0.5).clamp(0.0, 1.0).toDouble();
    final fadeEnd = (widget.start + 0.25).clamp(0.0, 1.0).toDouble();
    _fade = CurvedAnimation(
      parent: _controller,
      curve: Interval(widget.start, fadeEnd, curve: Curves.easeOut),
    );
    _scale = Tween<double>(begin: 0.55, end: 1).animate(CurvedAnimation(
      parent: _controller,
      curve: Interval(widget.start, end, curve: Curves.easeOutBack),
    ));
    // Cards start inside the scene and travel out to their final positions.
    _slide = Tween<Offset>(begin: widget.from, end: Offset.zero).animate(
        CurvedAnimation(
      parent: _controller,
      curve: Interval(widget.start, end, curve: Curves.easeOutBack),
    ));
    if (widget.reduced) {
      _controller.value = 1;
    } else if (widget.active) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _PopIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      if (widget.reduced) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: _scale,
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: _fade,
          child: SlideTransition(position: _slide, child: widget.child),
        ),
      );
}

/// Writes the real values onto the three blank metric cards that live in the
/// Lottie scene on page 4 (behind the chart). All coordinates are in the
/// illustration's 300x300 space so the text lines up with those cards.
class _DashboardMetrics extends StatelessWidget {
  const _DashboardMetrics({required this.controller});

  final AnimationController controller;

  static const List<({String value, String label, double top})> _items = [
    (value: 'ETB 12,800', label: 'Credit sales', top: 63),
    (value: 'ETB 24', label: 'Customers owe', top: 135),
    (value: 'ETB 8,600', label: 'Payments', top: 207),
  ];

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          for (var i = 0; i < _items.length; i++)
            _metric(i, _items[i].value, _items[i].label, _items[i].top),
        ],
      );

  Widget _metric(int i, String value, String label, double top) {
    // Frames 8-16, 12-20 and 16-24 of the 120-frame dashboard Lottie are
    // when the three blank cards appear. Match those so the numbers write
    // themselves onto the cards as each one pops in.
    final start = 0.067 + i * 0.033;
    final end = (start + 0.10).clamp(0.0, 1.0).toDouble();
    return Positioned(
      left: 211,
      top: top,
      width: 78,
      child: FadeTransition(
        opacity: CurvedAnimation(
          parent: controller,
          curve: Interval(start, end, curve: Curves.easeOut),
        ),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.25, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: controller,
            curve: Interval(start, end, curve: Curves.easeOutBack),
          )),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: DubeColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 8,
                  color: DubeColors.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Illustration extends StatelessWidget {
  const _Illustration({
    required this.index,
    required this.active,
    required this.reduced,
  });

  final int index;
  final bool active;
  final bool reduced;

  static const List<String> assets = [
    'assets/animations/welcome.json',
    'assets/animations/give_credit.json',
    'assets/animations/record_payment.json',
    'assets/animations/dashboard.json',
  ];

  @override
  Widget build(BuildContext context) => Lottie.asset(
        assets[index],
        // A stopped controller holds a finished, readable frame instead
        // of an empty first frame when motion is reduced.
        controller: reduced
            ? AlwaysStoppedAnimation<double>(index == 0 ? 0.35 : 0.92)
            : null,
        animate: active && !reduced,
        repeat: index == 0 && !reduced,
        // The dashboard scene plays at 40 fps (3s) so page 4 feels snappier;
        // the metric text uses the matching duration below.
        frameRate: FrameRate(index == 3 ? 40 : 30),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Icon(
          Icons.auto_awesome_rounded,
          color: Colors.white54,
          size: 72,
        ),
      );
}

/// A soft glow that keeps wide desktop panels from looking empty.
class _BackdropGlow extends StatelessWidget {
  const _BackdropGlow();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.35, -0.25),
            radius: 0.9,
            colors: [Color(0x244F8FFF), Color(0x00000000)],
          ),
        ),
      );
}

class _FadeInLogo extends StatefulWidget {
  const _FadeInLogo({
    required this.active,
    required this.reduced,
    this.size = 34,
    this.dark = true,
  });

  final bool active;
  final bool reduced;
  final double size;
  final bool dark;

  @override
  State<_FadeInLogo> createState() => _FadeInLogoState();
}

class _FadeInLogoState extends State<_FadeInLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 1, curve: Curves.easeOut),
    );
    if (widget.reduced) {
      _controller.value = 1;
    } else if (widget.active) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _FadeInLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      if (widget.reduced) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: DubeLogo(size: widget.size, dark: widget.dark),
      );
}

/// Native, staggered details that complement each Lottie illustration.
class _SlideDetails extends StatefulWidget {
  const _SlideDetails({
    required this.index,
    required this.active,
    required this.reduced,
  });

  final int index;
  final bool active;
  final bool reduced;

  @override
  State<_SlideDetails> createState() => _SlideDetailsState();
}

class _SlideDetailsState extends State<_SlideDetails>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (widget.reduced) {
      _controller.value = 1;
    } else if (widget.active) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _SlideDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      if (widget.reduced) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _stagger(int i, Widget child, {bool slide = true}) {
    final start = (i * 0.14).clamp(0.0, 0.7);
    final end = (start + 0.34).clamp(0.0, 1.0);
    final curve = Interval(start, end, curve: Curves.easeOutCubic);
    final faded = FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: curve),
      child: child,
    );
    // Slide 2's figures ride inside the moving credit slip. Any independent
    // vertical slide here would make them drift off the card, so that slide
    // uses a fade-only reveal and stays glued to the slip.
    if (!slide) return faded;
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.08),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: _controller, curve: curve)),
      child: faded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    switch (widget.index) {
      case 0:
        return Wrap(
          spacing: DubeSpace.s8,
          runSpacing: DubeSpace.s8,
          children: [
            _stagger(0, _chip(Icons.account_balance_wallet_outlined,
                s.tr('creditSales'), DubeColors.blue)),
            _stagger(1, _chip(Icons.payments_outlined,
                s.tr('paymentsReceived'), DubeColors.green)),
            _stagger(2, _chip(Icons.insights_outlined,
                s.tr('reportsTitle'), DubeColors.orange)),
          ],
        );
      case 1:
        return Column(
          children: [
            _stagger(0, _line(s.tr('onboardingItemOne'), 350), slide: false),
            const SizedBox(height: 2),
            _stagger(1, _line(s.tr('onboardingItemTwo'), 550), slide: false),
            const SizedBox(height: 4),
            _stagger(2, _total(1400), slide: false),
          ],
        );
      case 2:
        return Column(
          children: [
            _stagger(0, _miniRow(s.tr('outstandingBalance'), 2400,
                DubeColors.ink, DubeColors.fill)),
            const SizedBox(height: DubeSpace.s8),
            _stagger(1, _miniRow(s.tr('onboardingAfterLabel'), 400,
                DubeColors.green, DubeColors.greenTint)),
          ],
        );
      default:
        return Column(
          children: [
            _stagger(0, _stat(s.tr('creditSales'), 12800,
                Icons.trending_up_rounded, DubeColors.blue)),
            const SizedBox(height: 6),
            _stagger(1, _stat(s.tr('customersOwing'), 24,
                Icons.people_outline_rounded, DubeColors.navyMid)),
            const SizedBox(height: 6),
            _stagger(2, _stat(s.tr('paymentsReceived'), 8600,
                Icons.payments_outlined, DubeColors.green)),
          ],
        );
    }
  }

  Widget _chip(IconData icon, String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(DubeTheme.radiusFull),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      );

  Widget _line(String name, int price) => Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                color: DubeColors.inkSoft,
              ),
            ),
          ),
          Text(
            DubeFormat.money(price),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: DubeColors.ink,
            ),
          ),
        ],
      );

  Widget _total(double value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: DubeColors.navy,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            Flexible(
              child: Text(
                context.s.tr('totalPrice'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  color: DubeColors.onNavy,
                ),
              ),
            ),
            const Spacer(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: _CountUp(
                  from: 0,
                  to: value,
                  active: widget.active,
                  reduced: widget.reduced,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _miniRow(String label, double value, Color color, Color background) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  color: color,
                ),
              ),
            ),
            const Spacer(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: _CountUp(
                  from: label == context.s.tr('onboardingAfterLabel') ? 2400 : 0,
                  to: value,
                  active: widget.active,
                  reduced: widget.reduced,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _stat(String label, double value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: DubeColors.fill,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: _CountUp(
                from: 0,
                to: value,
                active: widget.active,
                reduced: widget.reduced,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: DubeColors.ink,
                ),
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 8,
                color: DubeColors.inkSoft,
              ),
            ),
          ],
        ),
      );
}

/// Animates a financial figure (up or down) with an eased curve.
class _CountUp extends StatefulWidget {
  const _CountUp({
    required this.from,
    required this.to,
    required this.active,
    required this.reduced,
    required this.style,
  });

  final double from;
  final double to;
  final bool active;
  final bool reduced;
  final TextStyle? style;

  @override
  State<_CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<_CountUp> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    if (widget.reduced) {
      _controller.value = 1;
    } else if (widget.active) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _CountUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      if (widget.reduced) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final value =
              widget.from + (widget.to - widget.from) * _animation.value;
          return Text(DubeFormat.money(value), style: widget.style);
        },
      );
}

class _PageDots extends StatelessWidget {
  const _PageDots({
    required this.count,
    required this.current,
    required this.reduced,
  });

  final int count;
  final int current;
  final bool reduced;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: reduced ? Duration.zero : const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: DubeSpace.s4),
              width: i == current ? 24 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: i == current
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(DubeTheme.radiusFull),
              ),
            ),
        ],
      );
}
