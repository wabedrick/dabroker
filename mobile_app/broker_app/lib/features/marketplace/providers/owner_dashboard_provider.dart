import 'package:broker_app/core/auth/owner_access.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ownerVerificationSummaryProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final user = ref.watch(authStateProvider.select((s) => s.user));
  if (!canManageOwnerAccount(user)) throw StateError('Owner account required');
  final response = await ref
      .watch(dioClientProvider)
      .dio
      .get<Map<String, dynamic>>('/marketplace/verifications');
  final data = response.data;
  if (data?['owner_verified'] is! bool) {
    throw const FormatException('Invalid verification response');
  }
  if (data?['owner_verified'] == true) return 'Verified owner';
  final cases = data?['data'];
  if (cases is! List) {
    throw const FormatException('Invalid verification response');
  }
  final identityCases = cases.whereType<Map>().where(
    (item) => item['kind'] == 'identity',
  );
  if (identityCases.isEmpty) return 'Verification not submitted';
  return switch (identityCases.first['status']) {
    'pending' || 'under_review' => 'Verification awaiting review',
    'rejected' => 'Verification needs attention',
    _ => 'Review your verification status',
  };
});

final ownerPlanSummaryProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final user = ref.watch(authStateProvider.select((s) => s.user));
  if (!canManageOwnerAccount(user)) throw StateError('Owner account required');
  final response = await ref
      .watch(dioClientProvider)
      .dio
      .get<Map<String, dynamic>>(
        '/marketplace/subscriptions/overview',
        queryParameters: {'country': 'UG'},
      );
  final data = response.data?['data'];
  if (data is! Map || !data.containsKey('current_plan')) {
    throw const FormatException('Invalid subscription response');
  }
  final plan = data['current_plan'];
  if (plan == null) return 'No current subscription';
  if (plan is! Map) throw const FormatException('Invalid subscription');
  return '${plan['name'] ?? 'Subscription'} · ${plan['status'] ?? 'Check status'}';
});
