import 'package:broker_app/app/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Switches between the three lists of the Explore tab. Sits under each
/// list's app bar, so the lists look like one screen.
class ExploreSwitcher extends StatelessWidget implements PreferredSizeWidget {
  const ExploreSwitcher({super.key, required this.current});

  /// The route of the list being shown.
  final String current;

  static const _lists = {
    'Properties': AppRoutes.properties,
    'Lodgings': AppRoutes.lodgingsTab,
    'Auctions': AppRoutes.auctions,
  };

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      height: 48,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: label, value: route) in _lists.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: route == current,
                child: InkWell(
                  onTap: route == current ? null : () => context.go(route),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 2.5,
                          color: route == current
                              ? colors.primary
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    // Three names share a narrow row, also with large text.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          color: route == current
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
