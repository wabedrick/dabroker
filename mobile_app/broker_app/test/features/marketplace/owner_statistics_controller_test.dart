import 'package:broker_app/features/marketplace/models/owner_statistics.dart';
import 'package:broker_app/features/marketplace/providers/owner_statistics_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'statistics_test_support.dart';

void main() {
  late StatisticsTestRepository repository;
  late OwnerStatisticsController controller;
  setUp(() {
    repository = StatisticsTestRepository();
    controller = OwnerStatisticsController(repository, (
      country: 'KE',
      organization: 'organization',
    ));
  });
  tearDown(() {
    if (controller.mounted) controller.dispose();
  });

  test('range changes reset the page and retain account scope', () async {
    final initial = controller.load();
    repository.requests.last.result.complete(statisticsPage());
    await initial;
    final page = controller.load(page: 2);
    repository.requests.last.result.complete(statisticsPage(page: 2));
    await page;
    final range = controller.load(days: 7);
    expect(repository.requests.last.days, 7);
    expect(repository.requests.last.page, 1);
    expect(repository.requests.last.scope, (
      country: 'KE',
      organization: 'organization',
    ));
    repository.requests.last.result.complete(statisticsPage());
    await range;
    expect(controller.state.days, 7);
    expect(controller.state.page, 1);
  });

  for (final failure in [false, true]) {
    test(
      'late old-range results cannot replace the selected range: failure=$failure',
      () async {
        final old = controller.load();
        final latest = controller.load(days: 90);
        repository.requests.last.result.complete(statisticsPage(id: 'latest'));
        await latest;
        if (failure) {
          repository.requests.first.result.completeError(
            const OwnerStatisticsFailure('Denied', statusCode: 403),
          );
        } else {
          repository.requests.first.result.complete(statisticsPage(id: 'old'));
        }
        await old;
        expect(controller.state.days, 90);
        expect(controller.state.result.requireValue.items.single.id, 'latest');
      },
    );
  }

  test('failed pages retry with the same scope, page and period', () async {
    final initial = controller.load(days: 365);
    repository.requests.last.result.complete(statisticsPage());
    await initial;
    final failed = controller.load(page: 3);
    repository.requests.last.result.completeError(
      const OwnerStatisticsFailure('Offline'),
    );
    await failed;
    expect(controller.state.result.hasError, isTrue);
    final retry = controller.load();
    expect(repository.requests.last.page, 3);
    expect(repository.requests.last.days, 365);
    repository.requests.last.result.complete(statisticsPage(page: 3));
    await retry;
    expect(controller.state.result.hasValue, isTrue);
  });

  test('server page metadata is reflected after a clamped result', () async {
    final pending = controller.load(page: 3);
    repository.requests.last.result.complete(statisticsPage(page: 2));
    await pending;
    expect(controller.state.page, 2);
  });

  test('unsupported ranges and invalid pages never issue requests', () async {
    await controller.load(days: 0);
    await controller.load(days: 10);
    await controller.load(page: 0);
    expect(repository.requests, isEmpty);
  });

  test('disposed statistics ignore late results and further reloads', () async {
    final pending = controller.load();
    controller.dispose();
    repository.requests.last.result.completeError(
      const OwnerStatisticsFailure('Offline'),
    );
    await pending;
    await controller.load();
    expect(repository.requests, hasLength(1));
  });
}
