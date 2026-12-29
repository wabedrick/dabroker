import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/diagnostics/startup_metrics.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/app/router_policy.dart';
import 'package:broker_app/app/routes.dart';
import 'package:go_router/go_router.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.onReady, this.from});

  /// The page requested before the session was restored (for example by a
  /// link); opened instead of the default destination.
  final String? from;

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
      // Destination pages have no transition, so the next frame shows them.
      final from = widget.from;
      context.go(
        isSafeReturnPath(from)
            ? from!
            : signedIn
            ? AppRoutes.home
            : AppRoutes.welcome,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        StartupMetrics.mark('ready_frame');
        widget.onReady?.call();
      });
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
    const background = AppColors.brandPrimary;
    const caption = Color(0xFF00100C);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: Brightness.light,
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
                        'assets/images/dabroker_logo.webp',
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
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _failed
                        ? 'We couldn’t open your saved session.'
                        : 'Find your next place.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: caption),
                  ),
                  const SizedBox(height: 28),
                  if (_failed)
                    FilledButton(
                      onPressed: _retry,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.brandPrimaryDark,
                      ),
                      child: const Text('Try Again'),
                    )
                  else
                    SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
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
