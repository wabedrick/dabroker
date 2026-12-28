import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/room.dart';
import 'package:flutter/material.dart';

class PropertyDetailSkeleton extends StatelessWidget {
  const PropertyDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: const [
          SkeletonBox(width: double.infinity, height: 220, borderRadius: 0),
          SizedBox(height: 24),
          SkeletonBox(width: 180, height: 24),
          SizedBox(height: 12),
          SkeletonBox(width: 140, height: 16),
          SizedBox(height: 24),
          SkeletonBox(width: double.infinity, height: 100),
          SizedBox(height: 24),
          SkeletonBox(width: double.infinity, height: 160),
        ],
      ),
    );
  }
}

class PropertyOwnerCard extends StatelessWidget {
  const PropertyOwnerCard({
    super.key,
    required this.owner,
    this.role,
    this.onContact,
    this.onWhatsApp,
  });

  final PropertyUserSummary owner;
  final String? role;
  final VoidCallback? onContact;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: colorScheme.primary.withAlpha((0.1 * 255).round()),
            child: Text(
              owner.name?.isNotEmpty == true
                  ? owner.name![0].toUpperCase()
                  : '?',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: colorScheme.primary),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  owner.name ?? 'Unknown',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (role != null)
                  Text(
                    role!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onWhatsApp != null)
            IconButton(
              tooltip: 'Chat on WhatsApp',
              onPressed: onWhatsApp,
              icon: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: Color(0xFF25D366),
              ),
            ),
          if (onContact != null)
            IconButton(
              tooltip: 'Message in App',
              onPressed: onContact,
              icon: const Icon(Icons.chat_bubble_outline),
            ),
        ],
      ),
    );
  }
}

class PropertyRoomsSection extends StatelessWidget {
  final List<Room> rooms;
  final String currency;

  const PropertyRoomsSection({
    super.key,
    required this.rooms,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    return ListingDetailSection(
      title: 'Rooms available',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...rooms.map(
            (room) => Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          room.name,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          formatMoney(
                            room.price,
                            room.currency,
                            compact: false,
                            fractionDigits: room.price.remainder(1) == 0
                                ? 0
                                : 2,
                          ),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          room.isAvailable ? Icons.check_circle : Icons.cancel,
                          size: 16,
                          color: room.isAvailable ? Colors.green : Colors.red,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          room.isAvailable ? 'Available' : 'Occupied',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: room.isAvailable
                                    ? Colors.green
                                    : Colors.red,
                              ),
                        ),
                      ],
                    ),
                    if (room.features.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: room.features
                            .map(
                              (f) => Chip(
                                label: Text(f),
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    if (room.description?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 8),
                      Text(
                        room.description!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The listing's description, collapsed to six lines until expanded.
class PropertyOverview extends StatefulWidget {
  const PropertyOverview({super.key, required this.description});

  final String description;

  @override
  State<PropertyOverview> createState() => _PropertyOverviewState();
}

class _PropertyOverviewState extends State<PropertyOverview> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return ListingDetailSection(
      title: 'Overview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.description,
            maxLines: _expanded ? null : 6,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? 'Show less' : 'Read more'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The remaining owner-supplied details as label/value rows.
class PropertyDetailsTable extends StatelessWidget {
  const PropertyDetailsTable({super.key, required this.rows});

  final List<({String label, String value})> rows;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return ListingDetailSection(
      title: 'Details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: Text(row.label, style: muted)),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(row.value, style: textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
