import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_widgets.dart';
import '../legal/terms_of_use.dart';
import '../widgets/ui/ui.dart';

/// Remembers, on this phone, that the introduction was shown and the Terms of
/// Use were accepted. The flag lives in the app's own storage, so deleting the
/// app and installing it again shows the introduction again.
class IntroStore {
  const IntroStore();

  static const String key = 'intro_terms_accepted_v1';

  Future<bool> isAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  Future<void> markAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
  }
}

/// Shows the introduction once, before Log in and Create account, and lets
/// [child] (the login page) through after the Terms of Use are accepted.
class IntroGate extends StatefulWidget {
  const IntroGate({
    required this.child,
    this.store = const IntroStore(),
    this.animate = true,
    super.key,
  });

  final Widget child;
  final IntroStore store;
  final bool animate;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  /// Null while the stored answer is being read.
  bool? _accepted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var accepted = false;
    try {
      accepted = await widget.store.isAccepted();
    } catch (_) {
      // If the answer cannot be read, show the introduction again.
    }
    if (mounted) setState(() => _accepted = accepted);
  }

  Future<void> _accept() async {
    try {
      await widget.store.markAccepted();
    } catch (_) {
      // The student has agreed; failing to remember it must not block them.
    }
    if (mounted) setState(() => _accepted = true);
  }

  @override
  Widget build(BuildContext context) {
    final accepted = _accepted;
    if (accepted == null) return const BrandLoadingScreen();
    if (accepted) return widget.child;
    return IntroPage(onAccepted: _accept, animate: widget.animate);
  }
}

/// What one slide of the introduction says.
class IntroSlide {
  const IntroSlide({
    required this.title,
    required this.message,
    required this.visual,
  });

  final String title;
  final String message;
  final IntroVisual visual;
}

enum IntroVisual { welcome, scan, budget, reports }

const List<IntroSlide> introSlides = <IntroSlide>[
  IntroSlide(
    title: 'Know where your money goes',
    message:
        'Personal Shopping Tracker helps you record what you buy, set a '
        'budget and see how much you spend, and on what.',
    visual: IntroVisual.welcome,
  ),
  IntroSlide(
    title: 'Scan instead of typing',
    message:
        'Take a photo of a receipt, a document or an order screenshot. The '
        'app reads the items and the total, and you check them before saving.',
    visual: IntroVisual.scan,
  ),
  IntroSlide(
    title: 'Stay inside your budget',
    message:
        'Set a weekly or monthly budget. You get an alert when you are '
        'close to it and when you go over it.',
    visual: IntroVisual.budget,
  ),
  IntroSlide(
    title: 'See it month by month',
    message:
        'Reports show your spending for every month and the category you '
        'spend the most on.',
    visual: IntroVisual.reports,
  ),
];

/// The introduction: a few swipeable slides, then the Terms of Use with a
/// tick box. Get started stays off until the box is ticked.
class IntroPage extends StatefulWidget {
  const IntroPage({required this.onAccepted, this.animate = true, super.key});

  final Future<void> Function() onAccepted;
  final bool animate;

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  final PageController _controller = PageController();
  int _page = 0;
  bool _agreed = false;
  bool _busy = false;

  int get _lastPage => introSlides.length;
  bool get _onTerms => _page == _lastPage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    _controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _getStarted() async {
    if (!_agreed || _busy) return;
    setState(() => _busy = true);
    await widget.onAccepted();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return _IntroScaffold(
      animate: widget.animate,
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerRight,
              child: AnimatedOpacity(
                opacity: _onTerms ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: TextButton(
                  onPressed: _onTerms ? null : () => _goTo(_lastPage),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white.withValues(alpha: 0.8),
                  ),
                  child: const Text('Skip'),
                ),
              ),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _controller,
              onPageChanged: (page) => setState(() => _page = page),
              children: [
                for (final slide in introSlides) _SlidePage(slide: slide),
                _TermsPage(
                  agreed: _agreed,
                  onChanged: (value) => setState(() => _agreed = value),
                ),
              ],
            ),
          ),
          _Dots(count: _lastPage + 1, current: _page),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
            child: _onTerms
                ? GradientButton(
                    label: 'Get started',
                    icon: Icons.arrow_forward_rounded,
                    busy: _busy,
                    onPressed: _agreed ? _getStarted : null,
                  )
                : GradientButton(
                    label: 'Next',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () => _goTo(_page + 1),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The aurora backdrop of the sign-in screens, with the page filling the
/// screen instead of one scrolling card.
class _IntroScaffold extends StatelessWidget {
  const _IntroScaffold({required this.child, this.animate = true});

  final Widget child;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.nightDeep,
      body: AuroraBackground(
        animate: animate,
        gradient: AppGradients.night,
        blobs: AuroraBlob.night,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == current ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: i == current
                  ? AppColors.spark
                  : Colors.white.withValues(alpha: 0.28),
            ),
          ),
      ],
    );
  }
}

/// A scrollable page, so a small phone or a large font never overflows.
class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _SlidePage extends StatelessWidget {
  const _SlidePage({required this.slide});

  final IntroSlide slide;

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      children: [
        _VisualFor(slide.visual),
        const SizedBox(height: 34),
        AuthHeading(title: slide.title, subtitle: slide.message),
      ],
    );
  }
}

class _VisualFor extends StatelessWidget {
  const _VisualFor(this.visual);

  final IntroVisual visual;

  @override
  Widget build(BuildContext context) {
    return switch (visual) {
      IntroVisual.welcome => const _WelcomeVisual(),
      IntroVisual.scan => const _ScanVisual(),
      IntroVisual.budget => const _BudgetVisual(),
      IntroVisual.reports => const _ReportsVisual(),
    };
  }
}

// ----------------------------------------------------------------- visuals

TextStyle _small({
  double alpha = 0.9,
  double size = 13,
  FontWeight weight = FontWeight.w700,
}) => TextStyle(
  color: Colors.white.withValues(alpha: alpha),
  fontSize: size,
  fontWeight: weight,
);

class _WelcomeVisual extends StatelessWidget {
  const _WelcomeVisual();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: 220),
      child: Center(child: AuthBrandMark(size: 112)),
    );
  }
}

class _ScanVisual extends StatelessWidget {
  const _ScanVisual();

  Widget _row(String name, String price) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(name, style: _small())),
        Text(price, style: _small()),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 220),
      child: Center(
        child: SizedBox(
          width: 250,
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            radius: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const GradientIconTile(
                      icon: Icons.document_scanner_rounded,
                      colors: AppColors.sky,
                      size: 38,
                    ),
                    const SizedBox(width: 10),
                    Text('Receipt', style: _small(size: 15)),
                  ],
                ),
                const SizedBox(height: 10),
                _row('Milk 1L', 'RM 6.50'),
                _row('Bread', 'RM 3.20'),
                _row('Eggs (10)', 'RM 4.90'),
                Divider(color: Colors.white.withValues(alpha: 0.2), height: 18),
                _row('Total', 'RM 14.60'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BudgetVisual extends StatelessWidget {
  const _BudgetVisual();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 220),
      child: Center(
        child: SizedBox(
          width: 250,
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            radius: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Monthly budget', style: _small())),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: const LinearGradient(colors: AppColors.amber),
                      ),
                      child: const Text(
                        'Warning',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'RM 1,512.00',
                  style: _small(size: 26, weight: FontWeight.w800, alpha: 1),
                ),
                Text('of RM 1,800.00', style: _small(alpha: 0.65)),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: 0.84,
                    minHeight: 10,
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFFFCD34D),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text('84% used', style: _small(alpha: 0.75, size: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportsVisual extends StatelessWidget {
  const _ReportsVisual();

  static const List<double> _bars = <double>[0.45, 0.62, 0.38, 0.8, 0.55, 0.95];
  static const List<String> _months = <String>['J', 'F', 'M', 'A', 'M', 'J'];

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 220),
      child: Center(
        child: SizedBox(
          width: 250,
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            radius: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Spending by month', style: _small()),
                const SizedBox(height: 14),
                SizedBox(
                  height: 100,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < _bars.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FractionallySizedBox(
                              heightFactor: _bars[i],
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(7),
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: i == _bars.length - 1
                                        ? AppColors.amber
                                        : AppColors.iris,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final month in _months)
                      Expanded(
                        child: Center(
                          child: Text(
                            month,
                            style: _small(alpha: 0.6, size: 11.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- terms

class _TermsPage extends StatelessWidget {
  const _TermsPage({required this.agreed, required this.onChanged});

  final bool agreed;
  final ValueChanged<bool> onChanged;

  Widget _point(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.spark, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: _small(alpha: 0.88, size: 13.5, weight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      children: [
        const AuthBrandMark(icon: Icons.fact_check_rounded, size: 76),
        const SizedBox(height: 28),
        const AuthHeading(
          title: 'Before you start',
          subtitle: 'Please read and accept the Terms of Use to continue.',
        ),
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _point(
                Icons.receipt_long_rounded,
                'Record every purchase. Anything you do not add or scan is '
                'not counted in your budget or reports.',
              ),
              _point(
                Icons.photo_camera_outlined,
                'Use a clear photo, then check every item and the total '
                'before you save.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Theme(
              data: Theme.of(context).copyWith(
                checkboxTheme: CheckboxThemeData(
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.7),
                    width: 1.6,
                  ),
                  fillColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? AppColors.primary
                        : Colors.transparent,
                  ),
                ),
              ),
              child: Checkbox(
                value: agreed,
                onChanged: (value) => onChanged(value ?? false),
              ),
            ),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () => onChanged(!agreed),
                    child: Text(
                      'I have read and agree to the ',
                      style: _small(alpha: 0.88, weight: FontWeight.w600),
                    ),
                  ),
                  const TermsLink(color: AppColors.spark),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
