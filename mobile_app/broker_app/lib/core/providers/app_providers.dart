import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/dio_client.dart';
import '../api/policy_prompt.dart';
import '../storage/storage_service.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError();
});

final storageServiceProvider = Provider<StorageService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return StorageService(prefs);
});

final cacheDirectoryProvider = Provider<String>((ref) {
  throw UnimplementedError();
});

final sessionExpiredControllerProvider = Provider<StreamController<void>>((
  ref,
) {
  final controller = StreamController<void>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});

final policyPromptProvider = Provider<PolicyPrompt>((ref) => PolicyPrompt());

final dioClientProvider = Provider<DioClient>((ref) {
  final cacheDir = ref.watch(cacheDirectoryProvider);
  final storage = ref.watch(storageServiceProvider);
  final sessionExpiredController = ref.watch(sessionExpiredControllerProvider);
  return DioClient(
    cacheDir: cacheDir,
    tokenGetter: () => storage.getAuthToken(),
    onPolicyRequired: ref.watch(policyPromptProvider).request,
    onSessionExpired: () {
      storage.clearAuthToken();
      storage.clearUser();
      if (!sessionExpiredController.isClosed) {
        sessionExpiredController.add(null);
      }
    },
  );
});
