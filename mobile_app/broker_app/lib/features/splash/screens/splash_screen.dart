import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/diagnostics/startup_metrics.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.onReady});

  /// Optional services start after the destination's first frame, so platform
  /// setup does not compete with secure-storage/session restoration.
  final VoidCallback? onReady;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      // Restore the local session immediately; never wait for a logo animation
      // or a remote API before allowing users into the app.
      await ref.read(authStateProvider.notifier).sessionReady;
      if (!mounted) return;
      final signedIn = ref.read(authStateProvider).isAuthenticated;
      StartupMetrics.mark('session_ready');
      final route = PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) =>
            signedIn ? const MainScreen() : const WelcomeScreen(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );
      Navigator.of(context).pushReplacement(route);
      StartupMetrics.trackRoute(route);
      final onReady = widget.onReady;
      WidgetsBinding.instance.addPostFrameCallback((_) => onReady?.call());
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() => _failed = false);
    ref.invalidate(authStateProvider);
    _restoreSession();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final background = dark
        ? AppColors.darkBackground
        : AppColors.backgroundLight;
    final accent = dark ? const Color(0xFFB8EBD1) : AppColors.brandPrimaryDark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: background,
          ),
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/dabroker_icon.png',
                        width: 80,
                        height: 80,
                        cacheWidth:
                            (80 * MediaQuery.devicePixelRatioOf(context))
                                .ceil(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'DaBroker',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _failed
                        ? 'We couldn’t open your saved session.'
                        : 'Find your next place.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (_failed)
                    FilledButton(
                      onPressed: _retry,
                      child: const Text('Try Again'),
                    )
                  else
                    SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                        semanticsLabel: 'Opening DaBroker',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
