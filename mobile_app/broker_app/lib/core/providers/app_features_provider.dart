import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_providers.dart';

/// What the server has switched on. Hiding a button is a courtesy: the server
/// refuses the action by itself.
class AppFeatures {
  const AppFeatures({this.digitalPurchases = false});

  /// Paid plans and listing promotions.
  final bool digitalPurchases;
}

final appFeaturesProvider = FutureProvider.autoDispose<AppFeatures>((
  ref,
) async {
  final response = await ref.watch(dioClientProvider).dio.get('/features');
  final body = response.data;
  final data = body is Map ? body['data'] : null;
  // Remember a good answer until the app closes; a failed one is asked again.
  ref.keepAlive();
  return AppFeatures(
    digitalPurchases: data is Map && data['digital_purchases'] == true,
  );
});

/// False until the server says otherwise.
final digitalPurchasesProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(appFeaturesProvider).valueOrNull?.digitalPurchases ?? false,
);
