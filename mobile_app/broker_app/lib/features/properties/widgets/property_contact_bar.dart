import 'package:flutter/material.dart';

/// Keeps prices and every action usable on small screens and at large text sizes.
class PropertyContactBar extends StatelessWidget {
  const PropertyContactBar({
    super.key,
    required this.price,
    required this.priceLabel,
    required this.isFavorite,
    required this.isSaving,
    required this.isContacting,
    required this.onFavorite,
    required this.onVisit,
    required this.onContact,
    this.onWhatsApp,
  });

  final String price;
  final String priceLabel;
  final bool isFavorite;
  final bool isSaving;
  final bool isContacting;
  final VoidCallback onFavorite;
  final VoidCallback onVisit;
  final VoidCallback onContact;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
                  Text(
                    price,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    priceLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: OutlinedButton(
                          onPressed: isSaving ? null : onFavorite,
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                          ),
                          child: isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Tooltip(
                                  message: isFavorite
                                      ? 'Remove saved property'
                                      : 'Save property',
                                  child: Icon(
                                    isFavorite
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: isFavorite
                                        ? colors.error
                                        : colors.onSurface,
                                  ),
                                ),
                        ),
                      ),
                      if (onWhatsApp != null)
                        SizedBox(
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
                        ),
                      ElevatedButton.icon(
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
                            : const Icon(
                                Icons.calendar_month_outlined,
                                size: 18,
                              ),
                        label: const Text('Visit'),
                      ),
                      OutlinedButton(
                        onPressed: isContacting ? null : onContact,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        child: const Text('Contact'),
                      ),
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
