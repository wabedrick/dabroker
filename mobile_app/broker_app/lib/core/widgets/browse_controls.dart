import 'package:flutter/material.dart';
import 'skeleton_box.dart';

class BrowseMapButton extends StatelessWidget {
  const BrowseMapButton({
    super.key,
    required this.onPressed,
    this.showList = false,
    required this.heroTag,
  });
  final VoidCallback onPressed;
  final bool showList;
  final String heroTag;
  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    heroTag: heroTag,
    onPressed: onPressed,
    elevation: 2,
    icon: Icon(showList ? Icons.view_agenda_outlined : Icons.map_outlined),
    label: Text(showList ? 'List' : 'Map'),
  );
}

class BrowseFilterChip extends StatelessWidget {
  const BrowseFilterChip({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool selected;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      avatar: Icon(
        icon,
        size: 18,
        color: selected
            ? Theme.of(context).chipTheme.checkmarkColor
            : Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      selected: selected,
      onSelected: (_) => onPressed(),
      showCheckmark: false,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
  );
}

class BrowsePinnedFilters extends SliverPersistentHeaderDelegate {
  BrowsePinnedFilters({required this.child, required this.height});
  final Widget child;
  final double height;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: SizedBox(height: height, child: child),
  );
  @override
  bool shouldRebuild(covariant BrowsePinnedFilters oldDelegate) =>
      oldDelegate.child != child || oldDelegate.height != height;
}

class BrowseCardSkeleton extends StatelessWidget {
  const BrowseCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AspectRatio(
          aspectRatio: 4 / 3,
          child: SkeletonBox(width: double.infinity, height: double.infinity),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SkeletonBox(width: 210, height: 22),
              const SizedBox(height: 10),
              const SkeletonBox(width: 155, height: 16),
              const SizedBox(height: 12),
              const SkeletonBox(width: 180, height: 18),
            ],
          ),
        ),
      ],
    ),
  );
}
