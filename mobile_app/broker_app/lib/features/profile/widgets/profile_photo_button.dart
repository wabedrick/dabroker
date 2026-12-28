import 'package:broker_app/core/widgets/account_photo.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// The account's photo. Tapping it chooses a new one, or removes it.
class ProfilePhotoButton extends ConsumerStatefulWidget {
  const ProfilePhotoButton({super.key, required this.user, this.radius = 36});

  final User user;
  final double radius;

  @override
  ConsumerState<ProfilePhotoButton> createState() => _ProfilePhotoButtonState();
}

class _ProfilePhotoButtonState extends ConsumerState<ProfilePhotoButton> {
  bool _saving = false;

  bool get _hasPhoto => widget.user.avatar?.trim().isNotEmpty == true;

  Future<void> _change() async {
    final remove = !_hasPhoto
        ? false
        : await showModalBottomSheet<bool>(
            context: context,
            builder: (context) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Choose a new photo'),
                    onTap: () => Navigator.pop(context, false),
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: const Text('Remove photo'),
                    onTap: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ),
          );
    if (!mounted || remove == null) return;
    if (remove) {
      await _save((account) => account.removePhoto(), 'Photo removed.');
      return;
    }

    XFile? photo;
    try {
      photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
    } catch (_) {
      _show(
        AppSnackBar.error(
          content: const Text('Could not open your photos. Please try again.'),
        ),
      );
      return;
    }
    if (!mounted || photo == null) return;
    final path = photo.path;
    await _save((account) => account.updatePhoto(path), 'Photo updated.');
  }

  Future<void> _save(
    Future<bool> Function(AuthStateNotifier account) change,
    String done,
  ) async {
    setState(() => _saving = true);
    final saved = await change(ref.read(authStateProvider.notifier));
    if (!mounted) return;
    setState(() => _saving = false);
    _show(
      saved
          ? AppSnackBar.success(content: Text(done))
          : AppSnackBar.error(
              content: Text(
                ref.read(authStateProvider).error ??
                    'Could not update your photo. Please try again.',
              ),
            ),
    );
  }

  void _show(SnackBar snack) {
    if (mounted) ScaffoldMessenger.of(context).showAppSnackBar(snack);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = _hasPhoto ? 'Change photo' : 'Add a photo';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _saving ? null : _change,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AccountPhoto(
                name: widget.user.name,
                url: widget.user.avatar,
                radius: widget.radius,
              ),
              if (_saving)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Color(0x73000000),
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(widget.radius * .6),
                      child: const CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                        semanticsLabel: 'Saving photo',
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 15,
                    color: colors.primary,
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
