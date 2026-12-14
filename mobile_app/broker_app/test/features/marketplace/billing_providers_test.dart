import 'dart:async';

import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/models/billing.dart';
import 'package:broker_app/features/marketplace/providers/billing_providers.dart';
import 'package:broker_app/features/marketplace/repositories/billing_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

class _Auth extends AuthStateNotifier {
  _Auth(StorageService storage) : super(_AuthRepository(), storage);

  void account(int? id) {
    state = AuthState(
      isAuthenticated: id != null,
      user: id == null
          ? null
          : User(
              id: id,
              name: 'Owner',
              preferredRole: 'owner',
              status: 'active',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
    );
  }
}

class _Repository implements BillingRepository {
  final pages = <Completer<BillingPage>>[];
  final receipts = <Completer<BillingReceipt>>[];

  @override
  Future<BillingPage> history({required int page}) {
    final result = Completer<BillingPage>();
    pages.add(result);
    return result.future;
  }

  @override
  Future<BillingReceipt> receipt(String id) {
    final result = Completer<BillingReceipt>();
    receipts.add(result);
    return result.future;
  }

  @override
  Future<void> cancel(String id) => throw UnimplementedError();
}

void main() {
  late _Auth auth;
  late _Repository repo;
  late ProviderContainer container;
  setUp(() async {
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
    auth = _Auth(storage);
    await auth.sessionReady;
    auth.account(1);
    repo = _Repository();
    container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => auth),
        billingRepositoryProvider.overrideWithValue(repo),
      ],
    );
  });
  tearDown(() => container.dispose());

  test(
    'account change discards in-flight history and receipt controllers',
    () async {
      final history = billingHistoryProvider(Object());
      final receipt = billingReceiptProvider((route: Object(), id: 'payment'));
      final historyListener = container.listen(history, (_, _) {});
      final receiptListener = container.listen(receipt, (_, _) {});
      addTearDown(historyListener.close);
      addTearDown(receiptListener.close);
      final oldHistory = container.read(history.notifier);
      final oldReceipt = container.read(receipt.notifier);
      auth.account(2);
      await container.pump();
      expect(oldHistory.mounted, isFalse);
      expect(oldReceipt.mounted, isFalse);
      expect(container.read(history.notifier), isNot(same(oldHistory)));
      expect(container.read(receipt.notifier), isNot(same(oldReceipt)));
      repo.pages.first.complete(BillingPage(payments: [], lastPage: 9));
      repo.receipts.first.completeError(
        const BillingFailure('Old account failure'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(history).result.isLoading, isTrue);
      expect(container.read(receipt).result.isLoading, isTrue);
      repo.pages.last.complete(BillingPage(payments: [], lastPage: 1));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(history).result.requireValue.lastPage, 1);
    },
  );

  test(
    'leaving a route releases controllers; reopening starts at page one',
    () async {
      final route = Object();
      final provider = billingHistoryProvider(route);
      final listener = container.listen(provider, (_, _) {});
      final old = container.read(provider.notifier);
      listener.close();
      await container.pump();
      expect(old.mounted, isFalse);
      final reopened = container.listen(provider, (_, _) {});
      addTearDown(reopened.close);
      expect(container.read(provider.notifier), isNot(same(old)));
      expect(container.read(provider).page, 1);
      repo.pages.first.completeError(const BillingFailure('Late failure'));
      repo.pages.last.complete(BillingPage(payments: [], lastPage: 1));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(provider).result.hasValue, isTrue);
    },
  );

  test('independent routes do not share pagination or errors', () async {
    final first = billingHistoryProvider(Object());
    final second = billingHistoryProvider(Object());
    final a = container.listen(first, (_, _) {});
    final b = container.listen(second, (_, _) {});
    addTearDown(a.close);
    addTearDown(b.close);
    repo.pages[0].complete(BillingPage(payments: [], lastPage: 3));
    repo.pages[1].complete(BillingPage(payments: [], lastPage: 1));
    await Future<void>.delayed(Duration.zero);
    final pending = container.read(first.notifier).load(page: 2);
    repo.pages.last.completeError(const BillingFailure('Offline'));
    await pending;
    expect(container.read(first).page, 2);
    expect(container.read(first).result.hasError, isTrue);
    expect(container.read(second).page, 1);
    expect(container.read(second).result.hasValue, isTrue);
  });
}
