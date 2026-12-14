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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    price,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Per room, per night · excluding taxes'),
                  Text(
                    available
                        ? 'Choose dates and a room to review your stay.'
                        : 'This lodging is currently unavailable.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: available ? onReserve : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(available ? 'Reserve' : 'Unavailable'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
