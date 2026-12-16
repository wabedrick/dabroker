import 'package:broker_app/core/auth/owner_access.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'subscription_providers.dart';
import 'verification_providers.dart';

final ownerVerificationSummaryProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final user = ref.watch(authStateProvider.select((s) => s.user));
  if (!canManageOwnerAccount(user)) throw StateError('Owner account required');
  final overview = await ref.watch(verificationRepositoryProvider).overview();
  return overview.ownerSummary;
});

final ownerPlanSummaryProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final user = ref.watch(authStateProvider.select((s) => s.user));
  if (!canManageOwnerAccount(user)) throw StateError('Owner account required');
  final overview = await ref.watch(subscriptionRepositoryProvider).overview((
    country: 'UG',
    organization: null,
  ));
  final plan = overview.plan;
  if (plan == null) return 'No current subscription';
  return '${plan.name} · ${plan.status}';
});
