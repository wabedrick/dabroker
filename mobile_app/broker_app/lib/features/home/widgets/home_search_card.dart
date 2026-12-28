import 'package:flutter/material.dart';

enum HomeSearchMode {
  buy('Buy', 'Homes, land and business space'),
  rent('Rent', 'Homes and rooms by the month'),
  stay('Stay', 'Any dates · 1 guest');

  const HomeSearchMode(this.label, this.hint);
  final String label, hint;
}

/// The large search box on Home: what for, then where.
class HomeSearchCard extends StatelessWidget {
  const HomeSearchCard({
    super.key,
    required this.mode,
    required this.onModeChanged,
    required this.onSearch,
  });
  final HomeSearchMode mode;
  final ValueChanged<HomeSearchMode> onModeChanged;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: theme.brightness == Brightness.dark
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      elevation: 2,
      shadowColor: colors.shadow.withValues(alpha: .25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                for (final option in HomeSearchMode.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: option == mode,
                      child: Material(
                        color: option == mode
                            ? colors.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => onModeChanged(option),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Center(
                              child: Text(
                                option.label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 15,
                                  color: option == mode
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          InkWell(
            onTap: onSearch,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: colors.primary, size: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mode == HomeSearchMode.stay
                              ? 'Where would you like to stay?'
                              : 'Where are you looking?',
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          mode.hint,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
