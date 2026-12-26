import 'package:broker_app/core/security/biometric_service.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SavedBookingsLock { locked, unlocking, unlocked, noScreenLock }

/// Guards the bookings saved on this phone. Offline, the app cannot learn that
/// its session was ended elsewhere, so the phone's owner must confirm first.
final savedBookingsLockProvider =
    StateNotifierProvider<SavedBookingsLockNotifier, SavedBookingsLock>((ref) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return SavedBookingsLockNotifier(ref.watch(biometricServiceProvider));
    });

class SavedBookingsLockNotifier extends StateNotifier<SavedBookingsLock> {
  SavedBookingsLockNotifier(this._device) : super(SavedBookingsLock.locked) {
    _lifecycle = AppLifecycleListener(onHide: _lock, onPause: _lock);
  }
  final BiometricService _device;
  late final AppLifecycleListener _lifecycle;

  /// Leaving the app locks the copies again. A phone's own unlock screen can
  /// also hide the app, so an unlock in progress is left to finish.
  void _lock() {
    if (state != SavedBookingsLock.unlocking) state = SavedBookingsLock.locked;
  }

  Future<void> unlock() async {
    if (state == SavedBookingsLock.unlocking ||
        state == SavedBookingsLock.unlocked) {
      return;
    }
    state = SavedBookingsLock.unlocking;
    final result = await _device.confirmOwner(
      'Confirm it is you to see your saved trips',
    );
    if (!mounted) return;
    state = switch (result) {
      OwnerCheck.confirmed => SavedBookingsLock.unlocked,
      OwnerCheck.notConfirmed => SavedBookingsLock.locked,
      OwnerCheck.noScreenLock => SavedBookingsLock.noScreenLock,
    };
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }
}
