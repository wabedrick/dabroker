import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/utils/device_time.dart';
import '../providers/auction_providers.dart';
import '../repositories/auction_repository.dart';
import 'auction_detail_screen.dart';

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
  bool _busy = false;
  String? _error;
  bool _money(String text) =>
      RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text) &&
      (double.tryParse(text) ?? -1) >= 0 &&
      double.parse(text) <= 9999999999999.99;
  bool get _ready =>
      _money(_starting.text) &&
      (_reserve.text.isEmpty ||
          _money(_reserve.text) &&
              double.parse(_reserve.text) >= double.parse(_starting.text)) &&
      _start.isAfter(DateTime.now()) &&
      _end.isAfter(_start);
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
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_ready) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auction = await ref.read(auctionRepositoryProvider).createAuction({
        'property_id': widget.property.id,
        'start_time': _start.toUtc().toIso8601String(),
        'end_time': _end.toUtc().toIso8601String(),
        'starting_price': _starting.text,
        if (_reserve.text.isNotEmpty) 'reserve_price': _reserve.text,
      });
      if (!mounted) return;
      ref.invalidate(auctionFeedProvider);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              AuctionDetailScreen(auctionPublicId: auction.publicId),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                    enabled: !_busy,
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
                    enabled: !_busy,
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
                    onPressed: _busy ? null : () => _pick(true),
                    icon: const Icon(Icons.calendar_month),
                    label: Text(formatDeviceTime(_start)),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Bidding closes',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(false),
                    icon: const Icon(Icons.calendar_month),
                    label: Text(formatDeviceTime(_end)),
                  ),
                  if (!_start.isAfter(DateTime.now()) || !_end.isAfter(_start))
                    const Text(
                      'Choose a future start and a later closing time.',
                    ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: AppNotice.error(message: _error!),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy || !_ready ? null : _submit,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              child: Text(_busy ? 'Scheduling…' : 'Schedule auction'),
            ),
          ],
        ),
      ),
    ),
  );
}
