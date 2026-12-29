import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import 'reset_password_screen.dart';

class EmailVerificationScreen extends ConsumerStatefulWidget {
  final String identifier;
  final String purpose;

  const EmailVerificationScreen({
    super.key,
    required this.identifier,
    required this.purpose,
  }) : password = null,
       from = null;

  /// The second sign-in step for administrators: the code completes the
  /// sign-in, so the password from the first step is sent with it.
  const EmailVerificationScreen.administratorSignIn({
    super.key,
    required this.identifier,
    required String this.password,
    this.from,
  }) : purpose = 'admin_login';

  final String? password;

  /// Where to continue after signing in; home when null.
  final String? from;

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  final _codeControllers = List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());
  bool _isResending = false;
  bool _trustDevice = false;

  @override
  void dispose() {
    for (var controller in _codeControllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  String get _verificationCode {
    return _codeControllers.map((c) => c.text).join();
  }

  Future<void> _handleVerify() async {
    if (ref.read(authStateProvider).isLoading || _isResending) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    if (_verificationCode.length != 6) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text(
            "Enter the complete 6-digit code from your email.",
          ),
        ),
      );
      return;
    }

    if (widget.purpose == 'password_reset') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ResetPasswordScreen(
            identifier: widget.identifier,
            otp: _verificationCode,
          ),
        ),
      );
      return;
    }

    final password = widget.password;
    if (password != null) {
      final signedIn = await ref
          .read(authStateProvider.notifier)
          .login(
            identifier: widget.identifier,
            password: password,
            code: _verificationCode,
            trustDevice: _trustDevice,
          );
      if (!mounted) return;
      if (signedIn) {
        replaceStackWith(context, widget.from ?? AppRoutes.home);
      } else {
        _showVerifyError();
      }
      return;
    }

    final success = await ref
        .read(authStateProvider.notifier)
        .verifyOtp(
          identifier: widget.identifier,
          otp: _verificationCode,
          purpose: widget.purpose,
        );

    if (!mounted) return;

    if (success) {
      replaceStackWith(context, AppRoutes.login);

      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: const Text("Email verified. You can now sign in."),
        ),
      );
    } else {
      _showVerifyError();
    }
  }

  void _showVerifyError() {
    final error = ref.read(authStateProvider).error;
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.error(
        content: Text(
          error ?? "Could not verify the code. Check it and try again.",
        ),
      ),
    );
  }

  Future<void> _handleResend() async {
    if (_isResending || ref.read(authStateProvider).isLoading) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() {
      _isResending = true;
    });

    final auth = ref.read(authStateProvider.notifier);
    final password = widget.password;
    final success = password != null
        ? await auth.resendLoginCode(
            identifier: widget.identifier,
            password: password,
          )
        : await auth.resendOtp(
            identifier: widget.identifier,
            purpose: widget.purpose,
          );

    if (!mounted) return;

    setState(() {
      _isResending = false;
    });

    if (success) {
      for (final controller in _codeControllers) {
        controller.clear();
      }
      _focusNodes.first.requestFocus();
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: const Text('A new code has been sent to your email.'),
        ),
      );
    } else {
      final error = ref.read(authStateProvider).error;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            error ?? "Could not resend the email. Please try again.",
          ),
        ),
      );
    }
  }

  Widget _buildCodeField(int index) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 50,
      child: TextFormField(
        controller: _codeControllers[index],
        focusNode: _focusNodes[index],
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        enabled: !_isResending,
        maxLength: 1,
        style: Theme.of(
          context,
        ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: colorScheme.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colorScheme.primary, width: 2),
          ),
        ),
        onChanged: (value) {
          if (value.isNotEmpty && index < 5) {
            _focusNodes[index + 1].requestFocus();
          } else if (value.isEmpty && index > 0) {
            _focusNodes[index - 1].requestFocus();
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final showSkeleton = authState.isLoading;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              // Back Button
              IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: showSkeleton
                    ? const KeyedSubtree(
                        key: ValueKey('email_verification_skeleton'),
                        child: _EmailVerificationSkeleton(),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('email_verification_form'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 32),
                            // Illustration
                            Center(
                              child: Container(
                                width: 120,
                                height: 120,
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.mark_email_unread_outlined,
                                  size: 60,
                                  color: colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(height: 32),
                            // Title
                            Text(
                              widget.password != null
                                  ? 'Sign-in Code'
                                  : 'Email Verification',
                              style: Theme.of(context).textTheme.displayMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              widget.identifier.contains('@')
                                  ? 'Check your inbox or spam folder at ${widget.identifier} for your verification code. If you need a new code, tap Resend Email. Enter the 6-digit code below and tap Verify Email.'
                                  : 'Check the inbox or spam folder of the email address associated with your account. If you need a new code, tap Resend Email. Enter the 6-digit code below and tap Verify Email.',
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(color: AppColors.textSecondary),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 48),
                            // Email code fields
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: List.generate(
                                6,
                                (index) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: _buildCodeField(index),
                                  ),
                                ),
                              ),
                            ),
                            if (widget.password != null) ...[
                              const SizedBox(height: 16),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: const Text(
                                  'Trust this device for 7 days',
                                ),
                                subtitle: const Text(
                                  'You will only need your password here. Do not choose this on a shared phone.',
                                ),
                                value: _trustDevice,
                                onChanged: (value) =>
                                    setState(() => _trustDevice = value!),
                              ),
                            ],
                            const SizedBox(height: 32),
                            // Verify Button
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: authState.isLoading
                                    ? null
                                    : _handleVerify,
                                child: authState.isLoading
                                    ? SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Theme.of(
                                                  context,
                                                ).colorScheme.onPrimary,
                                              ),
                                        ),
                                      )
                                    : const Text('Verify Email'),
                              ),
                            ),
                            const SizedBox(height: 24),
                            // Resend verification email
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  "Didn't receive the code? ",
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                TextButton(
                                  onPressed: _isResending || authState.isLoading
                                      ? null
                                      : _handleResend,
                                  child: _isResending
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('Resend Email'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmailVerificationSkeleton extends StatelessWidget {
  const _EmailVerificationSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        Center(child: SkeletonBox(width: 120, height: 120, borderRadius: 60)),
        const SizedBox(height: 32),
        const SkeletonBox(width: 160, height: 28),
        const SizedBox(height: 12),
        const SkeletonBox(width: 220, height: 18),
        const SizedBox(height: 48),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(
            6,
            (_) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SkeletonBox(height: 56, borderRadius: 14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
        SizedBox(width: double.infinity, child: SkeletonBox(height: 56)),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            SkeletonBox(width: 150, height: 16),
            SizedBox(width: 8),
            SkeletonBox(width: 70, height: 16),
          ],
        ),
      ],
    );
  }
}
