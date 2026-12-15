import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/promotion.dart';
import '../providers/promotion_providers.dart';
import 'promotion_packages_screen.dart';

class PropertyBoostScreen extends ConsumerStatefulWidget {
  const PropertyBoostScreen({super.key, required this.propertyId});
  final String propertyId;
  @override
  ConsumerState<PropertyBoostScreen> createState() =>
      _PropertyBoostScreenState();
}

class _PropertyBoostScreenState extends ConsumerState<PropertyBoostScreen> {
  final _route = Object();
  PromotionKey get _key => (route: _route, propertyId: widget.propertyId);
  DateTime? get _start => ref.read(propertyBoostProvider(_key)).start;
  bool get _busy => ref.read(propertyBoostProvider(_key)).busy;
  bool get _reserved => ref.read(propertyBoostProvider(_key)).reserved;
  String _date(DateTime? value) => value == null
      ? '—'
      : DateFormat('d MMM y, HH:mm').format(value.toLocal());

  Future<void> _schedule(IncludedBoost boost) async {
    final controller = ref.read(propertyBoostProvider(_key).notifier);
    final now = controller.now().toLocal();
    final last = boost.scheduleEnd(now);
    if (last.isBefore(now)) return;
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: last,
      initialDate:
          _start == null || _start!.isBefore(now) || _start!.isAfter(last)
          ? now
          : _start!,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start ?? now),
    );
    if (time == null || !mounted) return;
    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!controller.mounted) return;
    if (!controller.chooseStart(selected)) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text(
            'Choose a future time within your plan period and this month’s allowance.',
          ),
        ),
      );
      return;
    }
  }

  Future<void> _reserve() async {
    final controller = ref.read(propertyBoostProvider(_key).notifier);
    if (!await controller.reserve() || !mounted || !controller.mounted) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.success(
        content: const Text('Included boost reserved. No payment was charged.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = propertyBoostProvider(_key);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
      }
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Promote property')),
      body: state.catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  error is PromotionFailure
                      ? error.message
                      : 'Could not load promotion options. Please try again.',
                ),
                TextButton(
                  onPressed: controller.loadCatalog,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (data) {
          final boost = data.boost;
          final canReserve = boost.canReserve;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Icon(
                Icons.trending_up_rounded,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Give your property more visibility',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (data.title != null)
                Text(
                  data.title!,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              const SizedBox(height: 12),
              const Text(
                'Search promotions appear first in matching default results, followed by subscribed owners. Category, location and budget filters always apply; price and distance sorts keep their order.',
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Included search boost',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (boost.planName != null) Text(boost.planName!),
                      Text(
                        '${boost.remaining} of ${boost.allowance} boosts remaining',
                      ),
                      Text(
                        '${boost.durationDays} day boost · allowance resets ${_date(boost.resetsAt)}',
                      ),
                      if (boost.unavailableReason != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(boost.unavailableReason!),
                        ),
                    ],
                  ),
                ),
              ),
              const Text(
                'Use a standard search boost included with your subscription. Availability and allowance are checked before reservation. No payment is taken.',
              ),
              const Text(
                'Only approved, available and eligible properties can appear as Sponsored. A boost does not guarantee enquiries or a sale.',
              ),
              TextButton(
                onPressed: _busy || !canReserve ? null : () => _schedule(boost),
                child: Text(
                  _start == null
                      ? 'Start now · choose a later time'
                      : 'Start: ${_date(_start)}',
                ),
              ),
              if (_start != null)
                TextButton(
                  onPressed: _busy ? null : () => controller.chooseStart(null),
                  child: const Text('Start now'),
                ),
              FilledButton(
                onPressed: controller.canReserve ? _reserve : null,
                child: Text(
                  _reserved
                      ? 'Boost reserved'
                      : _busy
                      ? 'Reserving…'
                      : 'Use included boost',
                ),
              ),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PromotionPackagesScreen(
                            propertyId: widget.propertyId,
                          ),
                        ),
                      ),
                child: const Text('View promotion packages'),
              ),
              const Text('Recent promotion history'),
              const Text(
                'Impressions count sponsored search results delivered by the server. Views and enquiries count activity during the promotion, not unique visitors or confirmed advertising conversions.',
              ),
              state.history.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => AppNotice.error(
                  message: 'Could not load promotions.',
                  actionLabel: 'Retry',
                  onAction: () => controller.loadHistory(),
                ),
                data: (page) {
                  final items = page.items;
                  if (items.isEmpty) return const Text('No promotions yet.');
                  return Column(
                    children: [
                      for (final item in items)
                        ListTile(
                          title: Text(item.state),
                          subtitle: Text(
                            '${_date(item.startsAt)} — ${_date(item.endsAt)}\nImpressions: ${item.impressions} · Views: ${item.views} · Enquiries: ${item.enquiries}',
                          ),
                        ),
                      if (page.page < page.lastPage)
                        TextButton(
                          onPressed: state.history.isLoading
                              ? null
                              : () => controller.loadHistory(more: true),
                          child: const Text('Load more promotions'),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
