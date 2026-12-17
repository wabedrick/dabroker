import 'dart:math' as math;
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _opening = false;

  Future<void> _open(Widget screen, {bool guest = false}) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      if (guest) {
        replaceStackWith(context, AppRoutes.home);
      } else {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => screen));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final background = dark
        ? AppColors.darkBackground
        : AppColors.backgroundLight;
    final headline = theme.textTheme.displayLarge!.copyWith(
      color: Colors.white,
      fontSize: 42,
      height: 1.08,
      fontWeight: FontWeight.w400,
      letterSpacing: -1,
    );
    final brand = theme.textTheme.titleLarge!.copyWith(
      color: Colors.white,
      fontSize: 24,
      fontWeight: FontWeight.w700,
    );
    final actions = _WelcomeActions(
      enabled: !_opening,
      onCreate: () => _open(const RegisterScreen()),
      onSignIn: () => _open(const LoginScreen()),
      onGuest: () => _open(const MainScreen(), guest: true),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 840;
            final heroWidth = wide
                ? constraints.maxWidth * .56
                : constraints.maxWidth;
            double textHeight(String text, TextStyle style, double width) {
              final painter = TextPainter(
                text: TextSpan(text: text, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              )..layout(maxWidth: math.max(1, width));
              final height = painter.height;
              painter.dispose();
              return height;
            }

            final minHeroHeight =
                MediaQuery.paddingOf(context).top +
                24 +
                math.max(44, textHeight('DaBroker', brand, heroWidth - 104)) +
                32 +
                textHeight('Find your\nnext place.', headline, heroWidth - 48) +
                56;
            final heroHeight = math.max(
              minHeroHeight,
              (constraints.maxHeight * .46).clamp(300.0, 500.0),
            );
            Widget hero(double height) => SizedBox(
              height: height,
              child: _WelcomeHero(headline: headline, brand: brand),
            );
            final intro = TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - value)),
                  child: child,
                ),
              ),
              child: actions,
            );
            if (wide) {
              return SingleChildScrollView(
                child: SizedBox(
                  height: math.max(constraints.maxHeight, minHeroHeight),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 56,
                        child: hero(
                          math.max(constraints.maxHeight, minHeroHeight),
                        ),
                      ),
                      Expanded(
                        flex: 44,
                        child: Center(
                          child: SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 480),
                              child: intro,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  children: [
                    hero(heroHeight),
                    Transform.translate(
                      offset: const Offset(0, -24),
                      child: intro,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WelcomeHero extends StatelessWidget {
  const _WelcomeHero({required this.headline, required this.brand});
  final TextStyle headline, brand;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) => Image.asset(
            'assets/images/welcome_property.webp',
            fit: BoxFit.cover,
            alignment: const Alignment(0, -.12),
            cacheWidth:
                (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                    .ceil()
                    .clamp(320, 1440),
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) =>
                const ColoredBox(color: AppColors.brandPrimaryDark),
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xA6000000), Color(0x73000000), Color(0xD9000000)],
            stops: [0, .42, 1],
          ),
        ),
      ),
      SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 56),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/dabroker_icon.png',
                        width: 44,
                        height: 44,
                        cacheWidth: 132,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text('DaBroker', style: brand)),
                ],
              ),
              const Spacer(),
              Text('Find your\nnext place.', style: headline),
            ],
          ),
        ),
      ),
    ],
  );
}

class _WelcomeActions extends StatelessWidget {
  const _WelcomeActions({
    required this.enabled,
    required this.onCreate,
    required this.onSignIn,
    required this.onGuest,
  });
  final bool enabled;
  final VoidCallback onCreate, onSignIn, onGuest;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final primary = dark ? const Color(0xFFB8EBD1) : AppColors.brandPrimaryDark;
    final foreground = dark ? const Color(0xFF12362A) : Colors.white;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final textStyle = theme.textTheme.labelLarge?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? AppColors.darkBackground : AppColors.backgroundLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Properties to buy or rent.\nPlaces to stay.',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: enabled ? onCreate : null,
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: foreground,
                  minimumSize: const Size(48, 54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  shape: shape,
                  textStyle: textStyle,
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                label: const Text('Create Account'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: enabled ? onSignIn : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurface,
                  side: BorderSide(color: theme.colorScheme.outline),
                  minimumSize: const Size(48, 54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  shape: shape,
                  textStyle: textStyle,
                ),
                child: const Text('Sign In'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: enabled ? onGuest : null,
                iconAlignment: IconAlignment.end,
                style: TextButton.styleFrom(
                  foregroundColor: primary,
                  minimumSize: const Size(48, 48),
                  textStyle: textStyle,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Browse as Guest'),
              ),
              Text(
                'No account needed to explore.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
