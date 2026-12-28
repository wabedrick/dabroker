import 'package:flutter/material.dart';

class LodgingReservationBar extends StatelessWidget {
  const LodgingReservationBar({
    super.key,
    required this.price,
    required this.onReserve,
    this.available = true,
  });
  final String price;
  final VoidCallback onReserve;
  final bool available;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(price, style: theme.textTheme.titleLarge),
        const SizedBox(height: 2),
        Text(
          available
              ? 'Per room · excluding taxes'
              : 'This lodging is currently unavailable.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final reserve = FilledButton(
      onPressed: available ? onReserve : null,
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 28),
      ),
      child: Text(available ? 'Reserve' : 'Unavailable'),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .45,
            ),
            child: SingleChildScrollView(
              primary: false,
              child: largeText
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [summary, const SizedBox(height: 12), reserve],
                    )
                  : Row(
                      children: [
                        Expanded(child: summary),
                        const SizedBox(width: 12),
                        reserve,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
