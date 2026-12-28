import 'package:flutter/material.dart';

class ListingDetailHeader extends StatelessWidget {
  const ListingDetailHeader({
    super.key,
    required this.title,
    required this.category,
    this.price,
    this.location,
    this.caption,
    this.badges = const [],
  });
  final String title, category;

  /// Left out on pages whose bottom bar already shows the price.
  final String? price;
  final String? location, caption;
  final List<String> badges;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          category,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: theme.textTheme.headlineMedium?.copyWith(height: 1.2),
        ),
        if (location?.isNotEmpty == true) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  location!,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (price != null) ...[
          const SizedBox(height: 20),
          Text(
            price!,
            style: theme.textTheme.titleLarge?.copyWith(fontSize: 21),
          ),
        ],
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(
            caption!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: badges
                .map(
                  (label) => Chip(
                    label: Text(label),
                    avatar: Icon(
                      Icons.verified_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }
}

class ListingDetailSection extends StatelessWidget {
  const ListingDetailSection({
    super.key,
    required this.title,
    required this.child,
  });
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}

typedef ListingFact = ({String label, String value});

class ListingDetailFacts extends StatelessWidget {
  const ListingDetailFacts({super.key, required this.facts});
  final List<ListingFact> facts;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns =
          constraints.maxWidth >= 400 &&
              MediaQuery.textScalerOf(context).scale(14) < 22
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      final colors = Theme.of(context).colorScheme;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: facts
            .map(
              (fact) => SizedBox(
                width: width,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: .5),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fact.label,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          fact.value,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      );
    },
  );
}

class ListingFeatureList extends StatelessWidget {
  const ListingFeatureList({super.key, required this.features});
  final List<String> features;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: features
        .map(
          (feature) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    feature.replaceAll('_', ' '),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        )
        .toList(),
  );
}
