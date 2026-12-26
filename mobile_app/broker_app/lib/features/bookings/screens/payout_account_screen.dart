import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/data/models/payout_account.dart';
import 'package:broker_app/features/bookings/providers/payout_account_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets a host say where to be paid for stays.
class PayoutAccountScreen extends ConsumerWidget {
  const PayoutAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(payoutAccountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Payout details')),
      body: switch (account) {
        AsyncValue(:final error?) => MarketplaceStatusView(
          tone: FeedbackTone.error,
          icon: Icons.cloud_off_outlined,
          title: 'Could not load your payout details',
          message: ApiErrorHandler.getErrorMessage(error),
          onRetry: () => ref.invalidate(payoutAccountProvider),
        ),
        AsyncValue(hasValue: true, :final value) => _PayoutForm(current: value),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _PayoutForm extends ConsumerStatefulWidget {
  const _PayoutForm({this.current});
  final PayoutAccount? current;

  @override
  ConsumerState<_PayoutForm> createState() => _PayoutFormState();
}

class _PayoutFormState extends ConsumerState<_PayoutForm> {
  final _form = GlobalKey<FormState>();
  late final _provider = TextEditingController(text: widget.current?.provider);
  late final _name = TextEditingController(text: widget.current?.accountName);
  final _number = TextEditingController();
  late String _method = widget.current?.method ?? PayoutAccount.mobileMoney;
  bool _saving = false;
  Object? _error;

  bool get _mobile => _method == PayoutAccount.mobileMoney;

  @override
  void dispose() {
    _provider.dispose();
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      (value ?? '').trim().isEmpty ? 'Required' : null;

  String? _validNumber(String? value) {
    final number = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    final valid = _mobile
        ? RegExp(r'^\+?\d{9,15}$')
        : RegExp(r'^[A-Za-z0-9]{6,34}$');
    if (valid.hasMatch(number)) return null;
    return _mobile
        ? 'Enter a valid phone number'
        : 'Enter a valid account number';
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(payoutAccountProvider.notifier)
          .save(
            PayoutAccount(
              method: _method,
              provider: _provider.text.trim(),
              accountName: _name.text.trim(),
              accountNumber: _number.text.trim(),
            ),
          );
      if (!mounted) return;
      _number.clear();
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(content: const Text('Payout details saved.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'You are paid 24 hours after your guest checks in. Our team sends each payout to this account.',
          ),
          const SizedBox(height: 16),
          if (current != null)
            AppNotice(
              title: 'Current account',
              message:
                  '${current.provider} ${current.accountNumber}, ${current.accountName}',
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            AppNotice.error(message: ApiErrorHandler.getErrorMessage(_error)),
          ],
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: PayoutAccount.mobileMoney,
                label: Text('Mobile money'),
              ),
              ButtonSegment(value: PayoutAccount.bank, label: Text('Bank')),
            ],
            selected: {_method},
            onSelectionChanged: _saving
                ? null
                : (value) => setState(() => _method = value.first),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _provider,
            enabled: !_saving,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: _mobile ? 'Network' : 'Bank and branch',
              hintText: _mobile ? 'MTN or Airtel' : null,
            ),
            validator: _required,
          ),
          TextFormField(
            controller: _name,
            enabled: !_saving,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Name on the account',
              helperText: 'Exactly as registered',
            ),
            validator: _required,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _number,
            enabled: !_saving,
            keyboardType: _mobile ? TextInputType.phone : TextInputType.text,
            decoration: InputDecoration(
              labelText: _mobile ? 'Phone number' : 'Account number',
            ),
            validator: _validNumber,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save payout details'),
          ),
        ],
      ),
    );
  }
}
