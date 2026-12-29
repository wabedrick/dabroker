import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auth_provider.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/country_code_picker.dart';
import 'package:broker_app/core/widgets/legal_links.dart';
import 'email_verification_screen.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FieldScopeState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  late final _credentials = Listenable.merge([
    _nameController,
    _emailController,
    _phoneController,
    _passwordController,
    _confirmPasswordController,
  ]);
  static final _emailFormat = RegExp(
    r'^[^\s@]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$',
  );
  bool _agreed = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String _selectedRole = 'buyer';
  CountryCodeItem _selectedCountry = CountryCodes.defaultCountry;

  String _normalizePhone(String input) {
    final raw = input.replaceAll(RegExp(r'[\s()-]'), '');
    if (raw.isEmpty || raw.startsWith('+')) return raw;
    return '${_selectedCountry.dialCode}$raw';
  }

  bool get _isReady =>
      _agreed &&
      _validateName(_nameController.text) == null &&
      _validateEmail(_emailController.text) == null &&
      _validatePhone(_phoneController.text) == null &&
      _validatePassword(_passwordController.text) == null &&
      _validateConfirmation(_confirmPasswordController.text) == null;

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your name';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) {
      return 'Please enter your email';
    }
    if (!_emailFormat.hasMatch(email) ||
        email.startsWith('.') ||
        email.contains('..') ||
        email.split('@').first.endsWith('.')) {
      return 'Please enter a valid email';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final cleaned = value?.replaceAll(RegExp(r'[\s()-]'), '') ?? '';
    if (cleaned.isEmpty) return null;
    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(_normalizePhone(cleaned))) {
      return 'Please enter a valid phone number';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    if (value.length < 10) {
      return 'Password must be at least 10 characters';
    }
    return null;
  }

  String? _validateConfirmation(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (ref.read(authStateProvider).isLoading) return;
    if (!_formKey.currentState!.validate() || !_agreed) return;

    // Unfocus keyboard
    FocusScope.of(context).unfocus();

    final fullPhone = _normalizePhone(_phoneController.text);

    final registered = await ref
        .read(authStateProvider.notifier)
        .register(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          phone: fullPhone,
          countryCode: _selectedCountry.dialCode,
          password: _passwordController.text,
          passwordConfirmation: _confirmPasswordController.text,
          preferredRole: _selectedRole,
          agreedToPolicies: true,
        );
    if (!mounted) return;
    final state = ref.read(authStateProvider);
    if (!registered) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(state.error ?? 'Could not create your account.'),
        ),
      );
      return;
    }
    if (state.user?.status == 'active') {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: const Text("Account created. You can now sign in."),
        ),
      );
      replaceStackWith(context, AppRoutes.login);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EmailVerificationScreen(
          identifier: state.user?.email ?? _emailController.text.trim(),
          purpose: 'registration',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: FieldScope(
              key: _formKey,
              child: Opacity(
                opacity: authState.isLoading ? 0.6 : 1.0,
                child: IgnorePointer(
                  ignoring: authState.isLoading,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      // Back Button
                      if (Navigator.canPop(context))
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back),
                          padding: EdgeInsets.zero,
                          alignment: Alignment.centerLeft,
                        )
                      else
                        const SizedBox(height: 16),
                      const SizedBox(height: 16),
                      // Title
                      Text(
                        'Create Account',
                        style: Theme.of(context).textTheme.displayLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sign up to get started',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 32),
                      // Name Field
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          hintText: 'Enter your full name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        validator: _validateName,
                      ),
                      const SizedBox(height: 16),
                      // Email Field
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _emailController,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          hintText: 'Enter your email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        validator: _validateEmail,
                      ),
                      const SizedBox(height: 16),
                      // Phone Field
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _phoneController,
                        decoration: InputDecoration(
                          labelText: 'Phone Number (Optional)',
                          hintText: 'Enter phone number',
                          prefixIcon: InkWell(
                            onTap: () async {
                              final picked = await CountryCodes.showPicker(
                                context,
                              );
                              if (picked != null) {
                                setState(() => _selectedCountry = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _selectedCountry.flag,
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _selectedCountry.dialCode,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  const Icon(Icons.arrow_drop_down, size: 20),
                                  const SizedBox(width: 4),
                                ],
                              ),
                            ),
                          ),
                        ),
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        validator: _validatePhone,
                      ),
                      const SizedBox(height: 16),
                      // Role Selection
                      DropdownButtonFormField<String>(
                        initialValue: _selectedRole,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'I am a...',
                          prefixIcon: Icon(Icons.work_outline),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'buyer',
                            child: Text('Property seeker'),
                          ),
                          DropdownMenuItem(
                            value: 'seller',
                            child: Text('Property owner or landlord'),
                          ),
                          DropdownMenuItem(
                            value: 'host',
                            child: Text('Accommodation owner'),
                          ),
                          DropdownMenuItem(
                            value: 'professional',
                            child: Text('Professional service provider'),
                          ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedRole = value!;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      // Password Field
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _passwordController,
                        // Confirmation is checked against this field.
                        onChanged: (_) =>
                            _formKey.currentState?.revalidateEdited(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          hintText: 'Enter your password (min 10 characters)',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.next,
                        validator: _validatePassword,
                      ),
                      const SizedBox(height: 16),
                      // Confirm Password Field
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _confirmPasswordController,
                        decoration: InputDecoration(
                          labelText: 'Confirm Password',
                          hintText: 'Re-enter your password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscureConfirmPassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscureConfirmPassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword;
                              });
                            },
                          ),
                        ),
                        obscureText: _obscureConfirmPassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleRegister(),
                        validator: _validateConfirmation,
                      ),
                      const SizedBox(height: 16),
                      CheckboxListTile(
                        value: _agreed,
                        onChanged: (value) =>
                            setState(() => _agreed = value ?? false),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'I am 18 or older and I agree to the Terms of '
                          'Service and Community Guidelines, and have read '
                          'the Privacy Policy.',
                        ),
                      ),
                      const LegalLinksRow(),
                      const SizedBox(height: 16),
                      // Register Button
                      SizedBox(
                        width: double.infinity,
                        child: ListenableBuilder(
                          listenable: _credentials,
                          builder: (context, child) => ElevatedButton(
                            onPressed: authState.isLoading || !_isReady
                                ? null
                                : _handleRegister,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colorScheme.primary,
                              foregroundColor: colorScheme.onPrimary,
                              disabledBackgroundColor: colorScheme.onSurface
                                  .withValues(alpha: 0.12),
                              disabledForegroundColor: colorScheme.onSurface
                                  .withValues(alpha: 0.38),
                            ),
                            child: authState.isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Create Account'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Sign In Link
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Already have an account? ',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(context);
                            },
                            child: const Text('Sign In'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
