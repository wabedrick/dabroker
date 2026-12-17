import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/utils/device_time.dart';
import '../providers/auction_providers.dart';
import '../models/auction_schedule.dart';

class CreateAuctionScreen extends ConsumerStatefulWidget {
  const CreateAuctionScreen({super.key, required this.property});
  final Property property;
  @override
  ConsumerState<CreateAuctionScreen> createState() => _CreateAuctionState();
}

class _CreateAuctionState extends ConsumerState<CreateAuctionScreen>
    with WidgetsBindingObserver {
  late final _starting = TextEditingController(
    text: widget.property.price?.toStringAsFixed(2) ?? '',
  );
  final _reserve = TextEditingController();
  DateTime _start = DateTime.now().add(const Duration(hours: 1));
  DateTime _end = DateTime.now().add(const Duration(days: 1));
  AuctionSchedule get _schedule => AuctionSchedule(
    propertyId: widget.property.id,
    start: _start,
    end: _end,
    startingPrice: _starting.text,
    reservePrice: _reserve.text,
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _starting.dispose();
    _reserve.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final current = deviceLocalTime(start ? _start : _end);
    final day = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateUtils.dateOnly(DateTime.now()),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() {
      if (start) {
        _start = date;
      } else {
        _end = date;
      }
    });
    ref.read(auctionSchedulingProvider.notifier).clearError();
  }

  Future<void> _submit() async {
    final auction = await ref
        .read(auctionSchedulingProvider.notifier)
        .schedule(_schedule);
    if (auction != null && mounted) {
      context.pushReplacement(AppRoutes.auction(auction.publicId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final (:busy, :error) = ref.watch(auctionSchedulingProvider);
    final ready = _schedule.ready(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('Schedule auction')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                widget.property.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'Schedule bidding for this property. It must be approved and available, and your owner verification must be current.',
              ),
              ListingDetailSection(
                title: 'Bidding amounts',
                child: Column(
                  children: [
                    TextField(
                      controller: _starting,
                      enabled: !busy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            'Starting price (${widget.property.currency ?? 'UGX'})',
                        helperText: 'Use up to two decimal places.',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _reserve,
                      enabled: !busy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Private reserve (optional)',
                        helperText:
                            'Minimum acceptable amount. Kept private; must be at least the starting price.',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
              ListingDetailSection(
                title: 'Schedule in your local time',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Bidding opens',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _pick(true),
                      icon: const Icon(Icons.calendar_month),
                      label: Text(formatDeviceTime(_start)),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Bidding closes',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _pick(false),
                      icon: const Icon(Icons.calendar_month),
                      label: Text(formatDeviceTime(_end)),
                    ),
                    if (!_schedule.timesValid(DateTime.now()))
                      const Text(
                        'Choose a future start and a later closing time.',
                      ),
                  ],
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: AppNotice.error(message: error),
                ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: busy || !ready ? null : _submit,
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                child: Text(busy ? 'Scheduling…' : 'Schedule auction'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
