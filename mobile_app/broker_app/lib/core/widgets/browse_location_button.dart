import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../providers/location_provider.dart';

/// Shared interaction for the Properties and Lodgings header location toggle.
class BrowseLocationButton extends ConsumerStatefulWidget {
  const BrowseLocationButton({
    super.key,
    required this.active,
    required this.onLocated,
    required this.onClear,
    this.destination,
  });
  final bool active;
  final ValueChanged<Position> onLocated;
  final VoidCallback onClear;
  final ProviderListenable<Object?>? destination;

  @override
  ConsumerState<BrowseLocationButton> createState() =>
      _BrowseLocationButtonState();
}

class _BrowseLocationButtonState extends ConsumerState<BrowseLocationButton> {
  int _requestVersion = 0;

  @override
  Widget build(BuildContext context) {
    final destination = widget.destination;
    if (destination != null) {
      ref.listen<Object?>(destination, (previous, next) {
        if (previous != next) _requestVersion++;
      });
    }
    final location = ref.watch(locationProvider);
    return IconButton(
      tooltip: location.isLoading
          ? 'Finding your location'
          : widget.active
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
              widget.active ? Icons.location_on : Icons.location_on_outlined,
              color: widget.active
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
      onPressed: location.isLoading
          ? null
          : () async {
              if (widget.active) {
                widget.onClear();
                return;
              }
              final notifier = ref.read(locationProvider.notifier);
              final version = ++_requestVersion;
              final position = await notifier.getCurrentLocation();
              if (!context.mounted || version != _requestVersion) return;
              if (position != null) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                widget.onLocated(position);
                return;
              }
              final failure = ref.read(locationProvider);
              if (failure.error == null) return;
              final messenger = ScaffoldMessenger.of(context);
              messenger.hideCurrentSnackBar();
              messenger.showAppSnackBar(
                AppSnackBar.warning(
                  content: Text(failure.error!),
                  action:
                      failure.isServiceDisabled ||
                          failure.isPermissionPermanentlyDenied
                      ? SnackBarAction(
                          label: 'Settings',
                          onPressed: () async {
                            final opened = await notifier.openSettings();
                            if (!context.mounted || opened) return;
                            messenger.showAppSnackBar(
                              AppSnackBar.error(
                                content: const Text(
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
