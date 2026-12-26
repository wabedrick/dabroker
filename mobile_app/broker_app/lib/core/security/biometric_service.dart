import 'package:local_auth/local_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final biometricServiceProvider = Provider<BiometricService>((ref) {
  return BiometricService();
});

enum OwnerCheck { confirmed, notConfirmed, noScreenLock }

class BiometricService {
  BiometricService([LocalAuthentication? auth])
    : auth = auth ?? LocalAuthentication();

  final LocalAuthentication auth;

  Future<bool> isBiometricAvailable() async {
    try {
      final bool canAuthenticateWithBiometrics = await auth.canCheckBiometrics.timeout(const Duration(seconds: 3));
      final bool canAuthenticate =
          canAuthenticateWithBiometrics || await auth.isDeviceSupported().timeout(const Duration(seconds: 3));
      return canAuthenticate;
    } catch (_) {
      return false;
    }
  }

  /// Asks for the phone's fingerprint, face, PIN, pattern or passcode.
  /// Anything but a clear success counts as not confirmed.
  Future<OwnerCheck> confirmOwner(String reason) async {
    try {
      final confirmed = await auth
          .authenticate(localizedReason: reason)
          .timeout(const Duration(seconds: 60));
      return confirmed ? OwnerCheck.confirmed : OwnerCheck.notConfirmed;
    } on LocalAuthException catch (error) {
      return error.code == LocalAuthExceptionCode.noCredentialsSet
          ? OwnerCheck.noScreenLock
          : OwnerCheck.notConfirmed;
    } catch (_) {
      return OwnerCheck.notConfirmed;
    }
  }

  Future<bool> authenticate() async {
    try {
      final bool didAuthenticate = await auth.authenticate(
        localizedReason: 'Please authenticate to securely unlock DaBroker',
      ).timeout(const Duration(seconds: 60)); // Give user 60 seconds to authenticate
      return didAuthenticate;
    } catch (_) {
      return false;
    }
  }
}
