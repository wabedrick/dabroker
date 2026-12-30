import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/promotion.dart';
import '../providers/promotion_providers.dart';

class PromotionPackagesScreen extends ConsumerStatefulWidget {
  const PromotionPackagesScreen({super.key, required this.propertyId});
  final String propertyId;
  @override
  ConsumerState<PromotionPackagesScreen> createState() =>
      _PromotionPackagesState();
}

class _PromotionPackagesState extends ConsumerState<PromotionPackagesScreen> {
  final _route = Object();
  PromotionKey get _key => (route: _route, propertyId: widget.propertyId);
  DateTime? get _start => ref.read(promotionPackagesProvider(_key)).start;
  bool get _busy => ref.read(promotionPackagesProvider(_key)).busy;

  Future<void> _schedule() async {
    final controller = ref.read(promotionPackagesProvider(_key).notifier);
    final now = controller.now().toLocal();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: packageScheduleEnd(now),
      initialDate:
          _start == null ||
              _start!.isBefore(now) ||
              _start!.isAfter(packageScheduleEnd(now))
          ? now
          : _start!,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start ?? now),
    );
    if (time == null || !mounted) return;
    if (!controller.mounted) return;
    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!controller.chooseStart(selected)) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text('Choose a future start within the next 90 days.'),
        ),
      );
    }
  }

  Future<void> _checkout(String package) async {
    final controller = ref.read(promotionPackagesProvider(_key).notifier);
    if (!await controller.checkout(package)) return;
    try {
      if (!mounted || !controller.mounted) return;
      await context.push(AppRoutes.billing);
    } finally {
      controller.finishCheckout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = promotionPackagesProvider(_key);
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
      appBar: AppBar(title: const Text('Promotion packages')),
      body: state.catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: AppNotice.error(
            message: 'Could not load packages.',
            actionLabel: 'Retry',
            onAction: controller.load,
          ),
        ),
        data: (data) {
          final offers = data.packages;
          // The constant drops the test checkout from release builds.
          final sandbox = kDebugMode && controller.checkoutAvailable;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Optional visibility for approved, available properties. Promotions do not guarantee enquiries, rentals or sales.',
              ),
              if (kDebugMode && sandbox)
                const Text(
                  'DEVELOPMENT TEST — no real payment is collected. Activation requires server verification.',
                )
              else
                const Text('Purchases are not currently available.'),
              if (sandbox) ...[
                TextButton(
                  onPressed: _busy ? null : _schedule,
                  child: Text(
                    _start == null
                        ? 'Start now · choose a later time'
                        : 'Start: ${_start!.toLocal()}',
                  ),
                ),
                if (_start != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => controller.chooseStart(null),
                    child: const Text('Start now'),
                  ),
              ],
              if (_busy) const LinearProgressIndicator(),
              if (offers.isEmpty)
                const Text(
                  'No promotion packages are available in this country.',
                ),
              for (final offer in offers)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          offer.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${offer.price.formatted} · ${offer.durationDays} days',
                        ),
                        Text(
                          'Placement: ${offer.placement} · labelled Sponsored or Featured',
                        ),
                        if (kDebugMode && sandbox)
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _checkout(offer.code),
                            child: const Text('Prepare test checkout'),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
