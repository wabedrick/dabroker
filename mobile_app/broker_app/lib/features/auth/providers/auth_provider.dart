import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';

// Auth Repository Provider
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  final storage = ref.watch(storageServiceProvider);
  return AuthRepository(dioClient, storage);
});

// Auth State Provider
final authStateProvider = StateNotifierProvider<AuthStateNotifier, AuthState>((
  ref,
) {
  final authRepository = ref.watch(authRepositoryProvider);
  final storage = ref.watch(storageServiceProvider);
  final sessionExpired = ref.watch(sessionExpiredControllerProvider).stream;
  return AuthStateNotifier(
    authRepository,
    storage,
    onSessionExpired: sessionExpired,
  );
});

// Auth State
class AuthState {
  final User? user;
  final bool isLoading;
  final String? error;
  final bool isAuthenticated;

  AuthState({
    this.user,
    this.isLoading = false,
    this.error,
    this.isAuthenticated = false,
  });

  AuthState copyWith({
    User? user,
    bool? isLoading,
    String? error,
    bool? isAuthenticated,
  }) {
    return AuthState(
      user: user ?? this.user,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    );
  }
}

// Auth State Notifier
class AuthStateNotifier extends StateNotifier<AuthState> {
  final AuthRepository _authRepository;
  final StorageService _storage;
  StreamSubscription<void>? _sessionExpiredSubscription;

  AuthStateNotifier(
    this._authRepository,
    this._storage, {
    Stream<void>? onSessionExpired,
  }) : super(AuthState()) {
    sessionReady = _checkAuthStatus();
    if (onSessionExpired != null) {
      _sessionExpiredSubscription = onSessionExpired.listen((_) {
        handleSessionExpired();
      });
    }
  }

  void handleSessionExpired() {
    if (!mounted) return;
    state = AuthState();
  }

  @override
  void dispose() {
    _sessionExpiredSubscription?.cancel();
    super.dispose();
  }

  late final Future<void> sessionReady;

  Future<void> _checkAuthStatus() async {
    final token = await _storage.getAuthToken();
    if (!mounted || token == null || token.trim().isEmpty) return;
    User? user;
    try {
      final cached = _storage.getUser();
      if (cached != null) user = User.fromJson(cached);
    } on FormatException {
      await _storage.clearUser();
    } on TypeError {
      await _storage.clearUser();
    }
    if (mounted) state = AuthState(user: user, isAuthenticated: true);
  }

  Future<bool> register({
    required String name,
    required String email,
    String phone = '',
    String countryCode = '',
    required String password,
    required String passwordConfirmation,
    String? preferredRole,
    bool agreedToPolicies = false,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _authRepository.register(
        name: name,
        email: email,
        phone: phone,
        countryCode: countryCode,
        password: password,
        passwordConfirmation: passwordConfirmation,
        preferredRole: preferredRole,
        agreedToPolicies: agreedToPolicies,
      );

      state = state.copyWith(user: response.data, isLoading: false);

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// The server's answer when an administrator's password is right and a code
  /// was emailed to them.
  static const loginCodeRequired = 'LOGIN_CODE_REQUIRED';

  Future<bool> login({
    required String identifier,
    required String password,
    String? code,
    bool trustDevice = false,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _authRepository.login(
        identifier: identifier,
        password: password,
        code: code,
        trustDevice: trustDevice,
      );

      state = state.copyWith(
        user: response.data,
        isAuthenticated: true,
        isLoading: false,
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> verifyOtp({
    required String identifier,
    required String otp,
    required String purpose,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _authRepository.verifyOtp(
        identifier: identifier,
        otp: otp,
        purpose: purpose,
      );

      state = state.copyWith(isLoading: false);

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isLoading: true);

    try {
      await _authRepository.logout();
      state = AuthState(); // Reset to initial state
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Deletes the account and signs out. Throws when the server refuses.
  Future<void> deleteAccount(String password) async {
    await _authRepository.deleteAccount(password);
    if (mounted) state = AuthState();
  }

  Future<void> refreshProfile() async {
    try {
      final user = await _authRepository.getProfile();
      state = state.copyWith(user: user);
    } catch (e) {
      // Silently fail, user data might be outdated
    }
  }

  Future<bool> enableOwnerCapability(String capability) async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true);
    try {
      final user = await _authRepository.enableOwnerCapability(capability);
      state = state.copyWith(user: user, isLoading: false);
      return true;
    } catch (error) {
      state = state.copyWith(isLoading: false, error: error.toString());
      return false;
    }
  }

  Future<bool> updateProfile(Map<String, dynamic> data) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _authRepository.updateProfile(data);
      state = state.copyWith(user: user, isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> updatePhoto(String path) =>
      _changePhoto(() => _authRepository.updatePhoto(path));

  Future<bool> removePhoto() => _changePhoto(_authRepository.removePhoto);

  Future<bool> _changePhoto(Future<User> Function() change) async {
    try {
      final user = await change();
      // Ignore an answer that arrives after signing out.
      if (!mounted || state.user?.id != user.id) return false;
      state = state.copyWith(user: user);
      return true;
    } catch (error) {
      if (mounted) state = state.copyWith(error: error.toString());
      return false;
    }
  }

  Future<bool> resendOtp({
    required String identifier,
    required String purpose,
  }) async {
    state = state.copyWith(error: null);
    try {
      await _authRepository.resendOtp(identifier: identifier, purpose: purpose);
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  /// Emails an administrator a new sign-in code. The request succeeds by being
  /// told, again, that a code is required.
  Future<bool> resendLoginCode({
    required String identifier,
    required String password,
  }) async {
    state = state.copyWith(error: null);
    try {
      await _authRepository.login(identifier: identifier, password: password);
      return true;
    } catch (e) {
      final message = e.toString();
      if (message.contains(loginCodeRequired)) return true;
      state = state.copyWith(error: message);
      return false;
    }
  }

  Future<bool> forgotPassword({required String identifier}) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _authRepository.forgotPassword(identifier: identifier);
      state = state.copyWith(isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> resetPassword({
    required String identifier,
    required String otp,
    required String password,
    required String passwordConfirmation,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _authRepository.resetPassword(
        identifier: identifier,
        otp: otp,
        password: password,
        passwordConfirmation: passwordConfirmation,
      );
      state = state.copyWith(isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }
}
