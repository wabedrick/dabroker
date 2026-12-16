import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/owner_statistics.dart';
import '../providers/owner_statistics_providers.dart';

class OwnerStatisticsScreen extends ConsumerStatefulWidget {
  const OwnerStatisticsScreen({
    super.key,
    required this.country,
    this.organization,
  });
  final String country;
  final String? organization;
  @override
  ConsumerState<OwnerStatisticsScreen> createState() => _OwnerStatisticsState();
}

class _OwnerStatisticsState extends ConsumerState<OwnerStatisticsScreen> {
  final _route = Object();
  OwnerStatisticsKey get _key => (
    route: _route,
    country: widget.country,
    organization: widget.organization,
  );
  Future<void> _refresh() =>
      ref.read(ownerStatisticsProvider(_key).notifier).load();

  @override
  Widget build(BuildContext context) {
    final provider = ownerStatisticsProvider(_key);
    final state = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(title: const Text('Listing statistics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButton<int>(
            isExpanded: true,
            itemHeight: null,
            value: state.days,
            items: ownerStatisticsRanges
                .map(
                  (days) => DropdownMenuItem(
                    value: days,
                    child: Text('Last $days days'),
                  ),
                )
                .toList(),
            onChanged: (days) {
              if (days != null) ref.read(provider.notifier).load(days: days);
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '${widget.organization == null ? 'Personal listings' : 'Organization listings'} in the selected country. Enquiries count new conversations; saves count current favourites added in this period. These are not confirmed sales.',
            ),
          ),
          ...state.result.when(
            loading: () => const [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (error, _) => [
              if (error is OwnerStatisticsFailure && error.accessDenied)
                const Text(OwnerStatisticsFailure.accessDeniedMessage)
              else
                AppNotice.error(
                  message: 'Could not load statistics.',
                  actionLabel: 'Retry',
                  onAction: _refresh,
                ),
            ],
            data: (result) => [
              if (result.items.isEmpty)
                const Text('No listings in this country.'),
              for (final item in result.items)
                ListTile(
                  title: Text(item.title),
                  subtitle: Text(
                    '${item.status} · ${item.enquiries} enquiries · ${item.saves} saves',
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: state.page > 1
                        ? () => ref
                              .read(provider.notifier)
                              .load(page: state.page - 1)
                        : null,
                    child: const Text('Previous'),
                  ),
                  TextButton(
                    onPressed: state.page < result.lastPage
                        ? () => ref
                              .read(provider.notifier)
                              .load(page: state.page + 1)
                        : null,
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
