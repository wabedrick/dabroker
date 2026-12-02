import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AirbnbSearchBar extends StatelessWidget {
  const AirbnbSearchBar({
    super.key,
    this.searchQuery,
    this.locationName,
    this.checkIn,
    this.checkOut,
    this.guests = 1,
    required this.onTapWhere,
    required this.onTapDates,
    required this.onTapGuests,
    required this.onTapFilters,
  });

  final String? searchQuery;
  final String? locationName;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final int guests;

  final VoidCallback onTapWhere;
  final VoidCallback onTapDates;
  final VoidCallback onTapGuests;
  final VoidCallback onTapFilters;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final surface = colorScheme.surface;
    final outline = colorScheme.outlineVariant;

    String whereLabel = 'Anywhere';
    if (locationName != null && locationName!.isNotEmpty) {
      whereLabel = locationName!;
    } else if (searchQuery != null && searchQuery!.isNotEmpty) {
      whereLabel = searchQuery!;
    }

    String datesLabel = 'Any week';
    if (checkIn != null && checkOut != null) {
      final inStr = DateFormat('MMM d').format(checkIn!);
      final outStr = DateFormat('MMM d').format(checkOut!);
      datesLabel = '$inStr - $outStr';
    } else if (checkIn != null) {
       datesLabel = DateFormat('MMM d').format(checkIn!);
    }

    final guestsLabel = guests > 1 ? '$guests guests' : 'Add guests';

    final isActive = (searchQuery != null || locationName != null || checkIn != null || guests > 1);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: outline.withAlpha(100)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(15),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            // Search Icon
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 12),
              child: Icon(
                Icons.search,
                size: 24,
                color: isActive ? colorScheme.primary : colorScheme.onSurfaceVariant,
              ),
            ),

            // Segments
            Expanded(
              child: Row(
                children: [
                  _SearchSegment(
                    label: whereLabel,
                    isPlaceholder: whereLabel == 'Anywhere',
                    onTap: onTapWhere,
                  ),
                  _VerticalDivider(color: outline.withAlpha(100)),
                  _SearchSegment(
                    label: datesLabel,
                    isPlaceholder: datesLabel == 'Any week',
                    onTap: onTapDates,
                  ),
                  _VerticalDivider(color: outline.withAlpha(100)),
                  _SearchSegment(
                    label: guestsLabel,
                    isPlaceholder: guestsLabel == 'Add guests',
                    onTap: onTapGuests,
                  ),
                ],
              ),
            ),

            // Filter Button
             Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: onTapFilters,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                       shape: BoxShape.circle,
                       border: Border.all(color: outline.withAlpha(50)),
                    ),
                    child: Icon(
                      Icons.tune,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchSegment extends StatelessWidget {
  const _SearchSegment({
    required this.label,
    required this.isPlaceholder,
    required this.onTap,
  });

  final String label;
  final bool isPlaceholder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8), // subtle internal radius
          child: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: isPlaceholder ? FontWeight.w500 : FontWeight.w600,
                    color: isPlaceholder
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : Theme.of(context).colorScheme.onSurface,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  final Color color;
  const _VerticalDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 24,
      color: color,
    );
  }
}
