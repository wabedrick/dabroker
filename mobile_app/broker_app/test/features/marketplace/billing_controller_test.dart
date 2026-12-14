import 'dart:async';

import 'package:broker_app/features/marketplace/models/billing.dart';
import 'package:broker_app/features/marketplace/models/marketplace_money.dart';
import 'package:broker_app/features/marketplace/providers/billing_controller.dart';
import 'package:broker_app/features/marketplace/repositories/billing_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements BillingRepository {
  final pages = <({int page, Completer<BillingPage> result})>[];
  final receipts = <({String id, Completer<BillingReceipt> result})>[];
  final cancellations = <({String id, Completer<void> result})>[];

  @override
  Future<BillingPage> history({required int page}) {
    final result = Completer<BillingPage>();
    pages.add((page: page, result: result));
    return result.future;
  }

  @override
  Future<BillingReceipt> receipt(String id) {
    final result = Completer<BillingReceipt>();
    receipts.add((id: id, result: result));
    return result.future;
  }

  @override
  Future<void> cancel(String id) {
    final result = Completer<void>();
    cancellations.add((id: id, result: result));
    return result.future;
  }
}

BillingReceipt _receipt({
  bool sandbox = true,
  bool canCancel = true,
  String status = 'pending',
}) {
  final money = MarketplaceMoney(
    minorUnits: BigInt.from(101),
    currency: 'KES',
    decimals: 2,
  );
  return BillingReceipt(
    payment: BillingPayment(
      id: 'payment',
      purpose: 'subscription',
      status: status,
      provider: sandbox ? 'mock' : 'marzpay',
      amount: money,
    ),
    refunded: MarketplaceMoney(
      minorUnits: BigInt.zero,
      currency: 'KES',
      decimals: 2,
    ),
    sandbox: sandbox,
    canCancel: canCancel,
    refunds: [],
  );
}

void main() {
  test(
    'older page success and failure cannot replace the selected page',
    () async {
      final repo = _Repository();
      final controller = BillingHistoryController(repo);
      addTearDown(controller.dispose);
      final first = controller.load();
      final second = controller.load(page: 2);
      final third = controller.load(page: 3);
      final latest = BillingPage(payments: [], lastPage: 3);
      repo.pages[2].result.complete(latest);
      await third;
      repo.pages[0].result.complete(BillingPage(payments: [], lastPage: 1));
      repo.pages[1].result.completeError(const BillingFailure('Offline'));
      await Future.wait([first, second]);
      expect(controller.state.page, 3);
      expect(controller.state.result.requireValue, same(latest));
    },
  );

  test('history retry preserves the failed page', () async {
    final repo = _Repository();
    final controller = BillingHistoryController(repo);
    addTearDown(controller.dispose);
    final failed = controller.load(page: 2);
    repo.pages.single.result.completeError(const BillingFailure('Offline'));
    await failed;
    expect(controller.state.result.hasError, isTrue);
    final retry = controller.load();
    expect(repo.pages.last.page, 2);
    repo.pages.last.result.complete(BillingPage(payments: [], lastPage: 2));
    await retry;
    expect(controller.state.result.hasValue, isTrue);
  });

  test('disposed history ignores late data and further requests', () async {
    final repo = _Repository();
    final controller = BillingHistoryController(repo);
    var updates = 0;
    controller.addListener((_) => updates++, fireImmediately: false);
    final pending = controller.load();
    controller.dispose();
    final before = updates;
    repo.pages.single.result.complete(BillingPage(payments: [], lastPage: 1));
    await pending;
    await controller.load();
    expect(updates, before);
    expect(repo.pages, hasLength(1));
  });

  test(
    'receipt refresh ignores a late response from an earlier refresh',
    () async {
      final repo = _Repository();
      final controller = BillingReceiptController(
        repo,
        'payment',
        allowDevelopmentCancellation: true,
      );
      addTearDown(controller.dispose);
      final old = controller.load();
      final current = controller.load();
      repo.receipts[1].result.complete(_receipt(status: 'cancelled'));
      await current;
      repo.receipts[0].result.complete(_receipt());
      await old;
      expect(controller.state.result.requireValue.payment.status, 'cancelled');
      expect(controller.canCancel, isFalse);
    },
  );

  for (final scenario in [
    (debug: false, sandbox: true, canCancel: true, status: 'pending'),
    (debug: true, sandbox: false, canCancel: true, status: 'pending'),
    (debug: true, sandbox: true, canCancel: false, status: 'pending'),
    (debug: true, sandbox: true, canCancel: true, status: 'succeeded'),
  ]) {
    test('ineligible cancellation never sends a write: $scenario', () async {
      final repo = _Repository();
      final controller = BillingReceiptController(
        repo,
        'payment',
        allowDevelopmentCancellation: scenario.debug,
      );
      addTearDown(controller.dispose);
      final load = controller.load();
      repo.receipts.single.result.complete(
        _receipt(
          sandbox: scenario.sandbox,
          canCancel: scenario.canCancel,
          status: scenario.status,
        ),
      );
      await load;
      expect(await controller.cancel(), isFalse);
      expect(repo.cancellations, isEmpty);
    });
  }

  test(
    'cancel suppresses duplicate writes and waits for server status',
    () async {
      final repo = _Repository();
      final controller = BillingReceiptController(
        repo,
        'payment',
        allowDevelopmentCancellation: true,
      );
      addTearDown(controller.dispose);
      final load = controller.load();
      repo.receipts.single.result.complete(_receipt());
      await load;
      final pending = controller.cancel();
      expect(controller.state.busy, isTrue);
      expect(await controller.cancel(), isFalse);
      await controller.load();
      expect(repo.receipts, hasLength(1));
      expect(repo.cancellations.single.id, 'payment');
      expect(controller.state.result.requireValue.payment.status, 'pending');
      repo.cancellations.single.result.complete();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.busy, isTrue);
      repo.receipts.last.result.complete(_receipt(status: 'cancelled'));
      expect(await pending, isTrue);
      expect(controller.state.busy, isFalse);
      expect(controller.canCancel, isFalse);
      expect(controller.state.result.requireValue.payment.status, 'cancelled');
    },
  );

  test(
    'failed cancellation preserves receipt and provides safe retry feedback',
    () async {
      final repo = _Repository();
      final controller = BillingReceiptController(
        repo,
        'payment',
        allowDevelopmentCancellation: true,
      );
      addTearDown(controller.dispose);
      final load = controller.load();
      final receipt = _receipt();
      repo.receipts.single.result.complete(receipt);
      await load;
      final pending = controller.cancel();
      repo.cancellations.single.result.completeError(
        const BillingFailure('This checkout cannot be cancelled.'),
      );
      expect(await pending, isFalse);
      expect(controller.state.result.requireValue, same(receipt));
      expect(
        controller.state.commandError,
        'This checkout cannot be cancelled.',
      );
      expect(controller.canCancel, isTrue);
      final retry = controller.cancel();
      expect(controller.state.commandError, isNull);
      repo.cancellations.last.result.completeError(
        StateError('private diagnostics'),
      );
      await retry;
      expect(
        controller.state.commandError,
        'Could not cancel checkout. Refresh and retry.',
      );
    },
  );

  test('failed post-cancel refresh never invents a cancelled status', () async {
    final repo = _Repository();
    final controller = BillingReceiptController(
      repo,
      'payment',
      allowDevelopmentCancellation: true,
    );
    addTearDown(controller.dispose);
    final load = controller.load();
    repo.receipts.single.result.complete(_receipt());
    await load;
    final pending = controller.cancel();
    repo.cancellations.single.result.complete();
    await Future<void>.delayed(Duration.zero);
    repo.receipts.last.result.completeError(const BillingFailure('Offline'));
    await pending;
    expect(controller.state.result.hasError, isTrue);
    expect(controller.canCancel, isFalse);
    final retry = controller.load();
    repo.receipts.last.result.complete(_receipt(status: 'cancelled'));
    await retry;
    expect(repo.cancellations, hasLength(1));
    expect(controller.state.result.requireValue.payment.status, 'cancelled');
  });

  test(
    'disposing during cancellation discards the reply and follow-up fetch',
    () async {
      final repo = _Repository();
      final controller = BillingReceiptController(
        repo,
        'payment',
        allowDevelopmentCancellation: true,
      );
      final load = controller.load();
      repo.receipts.single.result.complete(_receipt());
      await load;
      final pending = controller.cancel();
      controller.dispose();
      repo.cancellations.single.result.complete();
      expect(await pending, isFalse);
      expect(repo.receipts, hasLength(1));
    },
  );
}
