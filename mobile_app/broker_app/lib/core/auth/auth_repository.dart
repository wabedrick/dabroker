import 'package:broker_app/core/api/api_endpoints.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/api/auth_api_client.dart';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:dio/dio.dart';

/// Whether the account can be deleted now, and what is in the way if not.
typedef AccountDeletionStatus = ({
  bool canDelete,
  List<String> blockers,
  int retentionYears,
});

class AuthRepository {
  final DioClient _dioClient;
  final StorageService _storage;
  late final AuthApiClient _apiClient;

  AuthRepository(this._dioClient, this._storage) {
    _apiClient = AuthApiClient(_dioClient.dio);
  }

  Future<AuthResponse> register({
    required String name,
    required String email,
    String phone = '',
    String countryCode = '',
    required String password,
    required String passwordConfirmation,
    String? preferredRole,
    bool agreedToPolicies = false,
  }) async {
    try {
      final policyVersion = agreedToPolicies ? await _policyVersion() : null;
      final trimmedEmail = email.trim();
      final authResponse = await _apiClient.register({
        'name': name.trim(),
        'email': trimmedEmail,
        if (phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (phone.trim().isNotEmpty && countryCode.trim().isNotEmpty)
          'country_code': countryCode.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
        'preferred_role': preferredRole ?? 'buyer',
        'accepted_policy_version': ?policyVersion,
      });

      return authResponse;
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  /// The terms in force now. Null when the server can't say; it then asks for
  /// agreement before the first post instead.
  Future<String?> _policyVersion() async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '/policies',
      );
      final data = response.data?['data'];
      return data is Map ? data['version'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  /// [code] is the emailed code administrators enter as their second step.
  /// With [trustDevice], later sign-ins on this device need only the password.
  Future<AuthResponse> login({
    required String identifier,
    required String password,
    String? code,
    bool trustDevice = false,
  }) async {
    try {
      final trusted = await _storage.getTrustedDeviceToken();
      final authResponse = await _apiClient.login({
        'identifier': identifier.trim(),
        'password': password,
        'device_name': 'mobile',
        if (code != null) 'otp': code.trim(),
        if (trustDevice) 'trust_device': true,
        'trusted_device_token': ?trusted,
      });

      // Save token and user data
      final token = authResponse.token;
      if (token == null || token.trim().isEmpty) {
        throw StateError('Sign-in did not return a session. Please try again.');
      }
      await _storage.saveAuthToken(token);
      if (authResponse.trustedDeviceToken case final trusted?) {
        await _storage.saveTrustedDeviceToken(trusted);
      }

      await _storage.saveUser(authResponse.data.toJson());

      return authResponse;
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<void> verifyOtp({
    required String identifier,
    required String otp,
    required String purpose,
  }) async {
    try {
      await _apiClient.verifyOtp({
        'identifier': identifier.trim(),
        'otp': otp.trim(),
        'purpose': purpose,
      });
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<void> resendOtp({
    required String identifier,
    required String purpose,
  }) async {
    try {
      await _apiClient.resendOtp({
        'identifier': identifier.trim(),
        'purpose': purpose,
      });
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<void> logout() async {
    try {
      if (await _storage.isLoggedIn) {
        await _apiClient.logout();
      }
    } catch (e) {
      // Continue with local logout even if API call fails
    } finally {
      await _dioClient.clearCache();
      await _storage.clearAuthToken();
      await _storage.clearUser();
    }
  }

  Future<AccountDeletionStatus> accountDeletionStatus() async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '/account/deletion',
      );
      final data = response.data!['data'] as Map<String, dynamic>;
      return (
        canDelete: data['can_delete'] == true,
        blockers: [...(data['blockers'] as List).whereType<String>()],
        retentionYears: (data['retention_years'] as num).toInt(),
      );
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  /// Permanently deletes the account, then everything it left on this phone.
  Future<void> deleteAccount(String password) async {
    try {
      await _dioClient.dio.post<Object?>(
        '/account/deletion',
        data: {'password': password, 'confirmed': true},
      );
    } catch (error) {
      throw RequestFailure.from(error);
    }
    await _dioClient.clearCache();
    await _storage.eraseEverything();
  }

  Future<User> getProfile() async {
    try {
      final response = await _apiClient.getProfile();
      final user = User.fromJson(response['data'] as Map<String, dynamic>);
      await _storage.saveUser(user.toJson());
      return user;
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<User> enableOwnerCapability(String capability) async {
    try {
      await _dioClient.dio.post(
        '/marketplace/owner-capabilities',
        data: {'capability': capability},
      );
    } catch (error) {
      throw RequestFailure.from(error);
    }
    return getProfile();
  }

  Future<User> updateProfile(Map<String, dynamic> data) async {
    try {
      final response = await _apiClient.updateProfile(data);
      final user = User.fromJson(response['data'] as Map<String, dynamic>);
      await _storage.saveUser(user.toJson());
      return user;
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  /// Replaces the account's photo with the picture at [path].
  Future<User> updatePhoto(String path) => _changePhoto(() async {
    final file = await MultipartFile.fromFile(path);
    return _dioClient.dio.post<Object?>(
      ApiEndpoints.profilePhoto,
      data: FormData.fromMap({'file': file}),
    );
  });

  Future<User> removePhoto() => _changePhoto(
    () => _dioClient.dio.delete<Object?>(ApiEndpoints.profilePhoto),
  );

  Future<User> _changePhoto(
    Future<Response<Object?>> Function() request,
  ) async {
    try {
      final body = (await request()).data as Map<String, dynamic>;
      final user = User.fromJson(body['data'] as Map<String, dynamic>);
      await _storage.saveUser(user.toJson());
      return user;
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  Future<void> forgotPassword({required String identifier}) async {
    try {
      await _apiClient.forgotPassword({'identifier': identifier.trim()});
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<void> resetPassword({
    required String identifier,
    required String otp,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      await _apiClient.resetPassword({
        'identifier': identifier.trim(),
        'otp': otp.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      });
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }
}
