import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [AppColors.darkBackground, AppColors.brandPrimaryDark]
                    : [AppColors.brandPrimaryDark, AppColors.brandPrimary],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          // Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  const Spacer(flex: 2),

                  // Logo
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Image.asset(
                        'assets/dabroker_icon.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  )
                      .animate()
                      .fadeIn(duration: 700.ms)
                      .scale(curve: Curves.easeOutBack),

                  const SizedBox(height: AppSpacing.xl),

                  // App Name
                  Text(
                    'DaBroker',
                    style: textTheme.displayMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                      .animate()
                      .fadeIn(delay: 300.ms)
                      .slideY(begin: 0.2, curve: Curves.easeOut),

                  const SizedBox(height: AppSpacing.sm),

                  // Tagline
                  Text(
                    'Your Real Estate & Lodging Marketplace',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  )
                      .animate()
                      .fadeIn(delay: 450.ms)
                      .slideY(begin: 0.2, curve: Curves.easeOut),

                  const Spacer(flex: 1),

                  // Value Props
                  _ValuePropRow(
                    icon: Icons.home_work_outlined,
                    text: 'Browse thousands of properties & lodgings',
                    delay: 550.ms,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ValuePropRow(
                    icon: Icons.location_on_outlined,
                    text: 'Find the best deals near you',
                    delay: 650.ms,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ValuePropRow(
                    icon: Icons.verified_user_outlined,
                    text: 'Verified listings, trusted hosts & owners',
                    delay: 750.ms,
                  ),

                  const Spacer(flex: 2),

                  // CTA Buttons
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.brandPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        );
                      },
                      child: Text(
                        'Sign In',
                        style: textTheme.labelLarge?.copyWith(
                          color: AppColors.brandPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  )
                      .animate()
                      .fadeIn(delay: 850.ms)
                      .slideY(begin: 0.3, curve: Curves.easeOut),

                  const SizedBox(height: AppSpacing.md),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const RegisterScreen(),
                          ),
                        );
                      },
                      child: Text(
                        'Create Account',
                        style: textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  )
                      .animate()
                      .fadeIn(delay: 950.ms)
                      .slideY(begin: 0.3, curve: Curves.easeOut),

                  const SizedBox(height: AppSpacing.xl),

                  // Guest browse hint
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const MainScreen(),
                        ),
                        (route) => false,
                      );
                    },
                    child: Text(
                      'Browse as Guest →',
                      style: textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.75),
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                  ).animate().fadeIn(delay: 1050.ms),

                  const SizedBox(height: AppSpacing.lg),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ValuePropRow extends StatelessWidget {
  const _ValuePropRow({
    required this.icon,
    required this.text,
    required this.delay,
  });

  final IconData icon;
  final String text;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
          ),
        ),
      ],
    ).animate().fadeIn(delay: delay).slideX(begin: -0.1, curve: Curves.easeOut);
  }
}
