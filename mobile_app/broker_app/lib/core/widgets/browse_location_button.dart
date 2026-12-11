import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../providers/location_provider.dart';

/// Shared interaction for the Properties and Lodgings header location toggle.
class BrowseLocationButton extends ConsumerWidget {
  const BrowseLocationButton({
    super.key,
    required this.active,
    required this.onLocated,
    required this.onClear,
  });
  final bool active;
  final ValueChanged<Position> onLocated;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = ref.watch(locationProvider);
    return IconButton(
      tooltip: location.isLoading
          ? 'Finding your location'
          : active
          ? 'Clear location'
          : 'Near me',
      icon: location.isLoading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Finding your location',
              ),
            )
          : Icon(
              active ? Icons.location_on : Icons.location_on_outlined,
              color: active ? Theme.of(context).colorScheme.primary : null,
            ),
      onPressed: location.isLoading
          ? null
          : () async {
              if (active) {
                onClear();
                return;
              }
              final notifier = ref.read(locationProvider.notifier);
              final position = await notifier.getCurrentLocation();
              if (!context.mounted) return;
              if (position != null) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                onLocated(position);
                return;
              }
              final failure = ref.read(locationProvider);
              if (failure.error == null) return;
              final messenger = ScaffoldMessenger.of(context);
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(
                SnackBar(
                  content: Text(failure.error!),
                  action:
                      failure.isServiceDisabled ||
                          failure.isPermissionPermanentlyDenied
                      ? SnackBarAction(
                          label: 'Settings',
                          onPressed: () async {
                            final opened = await notifier.openSettings();
                            if (!context.mounted || opened) return;
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not open Settings. Open your device settings to allow location.',
                                ),
                              ),
                            );
                          },
                        )
                      : null,
                ),
              );
            },
    );
  }
}
