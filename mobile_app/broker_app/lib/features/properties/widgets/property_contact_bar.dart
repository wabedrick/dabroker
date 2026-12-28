import 'package:flutter/material.dart';

/// Keeps prices and every action usable on small screens and at large text sizes.
class PropertyContactBar extends StatelessWidget {
  const PropertyContactBar({
    super.key,
    required this.price,
    required this.priceLabel,
    required this.isContacting,
    required this.onVisit,
    required this.onContact,
    this.onWhatsApp,
  });

  final String price;
  final String priceLabel;
  final bool isContacting;
  final VoidCallback onVisit;
  final VoidCallback onContact;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    final whatsApp = onWhatsApp == null
        ? null
        : SizedBox(
            width: 48,
            height: 48,
            child: OutlinedButton(
              onPressed: onWhatsApp,
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: const Color(0xFF25D366),
              ),
              child: const Tooltip(
                message: 'Contact the owner on WhatsApp',
                child: Icon(Icons.chat_bubble_outline_rounded),
              ),
            ),
          );
    final contact = OutlinedButton(
      onPressed: isContacting ? null : onContact,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      child: const Text('Contact'),
    );
    final visit = ElevatedButton.icon(
      onPressed: isContacting ? null : onVisit,
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      icon: isContacting
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.onPrimary,
              ),
            )
          : const Icon(Icons.calendar_month_outlined, size: 18),
      label: const Text('Visit'),
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.45,
            ),
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(price, style: theme.textTheme.titleLarge),
                      Text(
                        priceLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (largeText)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [?whatsApp, contact, visit],
                    )
                  else
                    Row(
                      children: [
                        if (whatsApp != null) ...[
                          whatsApp,
                          const SizedBox(width: 8),
                        ],
                        Expanded(child: contact),
                        const SizedBox(width: 8),
                        Expanded(child: visit),
                      ],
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
