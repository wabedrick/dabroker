import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/profile/widgets/profile_photo_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  final User user;

  const EditProfileScreen({super.key, required this.user});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  static final _phonePattern = RegExp(r'^\+?[0-9]{7,15}$');
  final _formKey = GlobalKey<FieldScopeState>();
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _bioController;

  bool _isLoading = false;

  bool get _canEditEmail => widget.user.roles.contains('super_admin');

  bool get _emailChanged =>
      _canEditEmail &&
      _emailController.text.trim() != (widget.user.email ?? '').trim();

  bool get _phoneChanged =>
      _phoneController.text.trim() != (widget.user.phone ?? '').trim();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.user.name);
    _emailController = TextEditingController(text: widget.user.email ?? '');
    _phoneController = TextEditingController(text: widget.user.phone ?? '');
    _bioController = TextEditingController(text: widget.user.bio ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    final data = {
      'name': _nameController.text.trim(),
      if (_emailChanged) 'email': _emailController.text.trim(),
      if (_phoneChanged) 'phone': _phoneController.text.trim(),
      'bio': _bioController.text.trim(),
    };

    final notifier = ref.read(authStateProvider.notifier);
    final success = await notifier.updateProfile(data);

    if (mounted) {
      setState(() {
        _isLoading = false;
      });

      if (success) {
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.success(content: const Text("Profile updated.")),
        );
        Navigator.pop(context);
      } else {
        final error = ref.read(authStateProvider).error;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: Text(
              error ?? "Could not update your profile. Please try again.",
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: FieldScope(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ProfilePhotoButton(user: widget.user, radius: 50),
                    ),
                    const SizedBox(height: 32),

                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      readOnly: !_canEditEmail,
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: const Icon(Icons.email_outlined),
                        helperText: _canEditEmail
                            ? null
                            : 'Only the main admin can change emails.',
                      ),
                      validator: (value) {
                        if (!_emailChanged) return null;
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your email';
                        }
                        if (!value.contains('@')) {
                          return 'Please enter a valid email';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (value) {
                        if (!_phoneChanged) return null;
                        if (!_phonePattern.hasMatch(value?.trim() ?? '')) {
                          return 'Enter 7 to 15 digits, optionally starting with +.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    TextFormField(
                      controller: _bioController,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Bio (Optional)',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _AccountId(id: widget.user.id),
                    const SizedBox(height: 32),

                    FilledButton(
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Save Changes',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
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

/// The number an organization needs to add this person as an employee.
class _AccountId extends StatelessWidget {
  const _AccountId({required this.id});

  final int id;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.badge_outlined),
    title: Text('Account ID: $id'),
    subtitle: const Text(
      'Give this to an organization that is adding you as an employee.',
    ),
    trailing: IconButton(
      tooltip: 'Copy account ID',
      icon: const Icon(Icons.copy_outlined),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: '$id'));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.success(content: const Text('Account ID copied.')),
        );
      },
    ),
  );
}

/// Edits the signed-in account (the `/profile/edit` route).
class CurrentAccountEditProfile extends ConsumerWidget {
  const CurrentAccountEditProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider.select((state) => state.user));
    // The route requires sign-in; this only covers the moment of sign-out.
    if (user == null) return const Scaffold();
    return EditProfileScreen(user: user);
  }
}
