import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:flutter_animate/flutter_animate.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkAuthAndNavigate();
  }

  Future<void> _checkAuthAndNavigate() async {
    await Future.delayed(const Duration(milliseconds: 2500));
    if (!mounted) return;

    final authState = ref.read(authStateProvider);
    final storage = ref.read(storageServiceProvider);
    final hasToken = await storage.getAuthToken();
    final isLoggedIn = authState.isAuthenticated || (hasToken != null && hasToken.isNotEmpty);

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => isLoggedIn ? const MainScreen() : const WelcomeScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.brandPrimary,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Logo
            Image.asset(
              'assets/dabroker_icon.png',
              width: 120,
              height: 120,
            ).animate().fadeIn(duration: 800.ms).scale(curve: Curves.easeOutBack),
            
            const SizedBox(height: 24),
            
            // App Name
            Text(
              'DaBroker',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.2, curve: Curves.easeOut),
            
            const SizedBox(height: 12),
            
            // Tagline
            Text(
              'Your Real Estate and Lodging Marketplace!',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ).animate().fadeIn(delay: 800.ms).slideY(begin: 0.2, curve: Curves.easeOut),
          ],
        ),
      ),
    );
  }
}
