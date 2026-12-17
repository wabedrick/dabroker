import 'dart:io';

import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_wizard_widgets.dart';
import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

/// Page navigation, per-step validation and photo picking shared by the
/// five-step listing wizards. The wizard supplies [wizardBusy] and
/// [submitListing]; each step's fields sit in a [FieldScope] keyed by
/// [stepKeys].
mixin ListingWizardSteps<T extends StatefulWidget> on State<T> {
  static const stepCount = 5;

  final pageController = PageController();
  final stepKeys = List.generate(
    stepCount,
    (_) => GlobalKey<FieldScopeState>(),
  );
  int currentStep = 0;
  bool changingStep = false;
  bool _pickingPhotos = false;
  final _picker = ImagePicker();

  /// True while the listing saves; navigation and photo picking wait.
  bool get wizardBusy;

  Future<void> submitListing();

  @override
  void dispose() {
    pageController.dispose();
    super.dispose();
  }

  Future<void> goToStep(int step) async {
    if (changingStep || wizardBusy || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      currentStep = step;
      changingStep = true;
    });
    try {
      if (MediaQuery.disableAnimationsOf(context)) {
        pageController.jumpToPage(step);
      } else {
        await pageController.animateToPage(
          step,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
        );
      }
    } finally {
      if (mounted) setState(() => changingStep = false);
    }
  }

  /// Validates the visible step, then moves on or, on the last, submits.
  void continueWizard() {
    if (changingStep || wizardBusy) return;
    if (stepKeys[currentStep].currentState?.validate() != true) {
      revealListingError(stepKeys[currentStep]);
      return;
    }
    if (currentStep == stepCount - 1) {
      submitListing();
    } else {
      goToStep(currentStep + 1);
    }
  }

  /// Opens [step] and shows its errors. Steps left earlier may be disposed,
  /// so submission checks the values themselves and comes here on failure.
  void showInvalidStep(int step) {
    setState(() => currentStep = step);
    pageController.jumpToPage(step);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      stepKeys[step].currentState?.validate();
      revealListingError(stepKeys[step]);
    });
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.warning(
        content: const Text('Please complete the required details.'),
      ),
    );
  }

  /// Adds photos from the gallery to [draft].
  Future<void> pickPhotos(ListingPhotoDraft draft) async {
    if (_pickingPhotos || wizardBusy) return;
    _pickingPhotos = true;
    try {
      final images = await _picker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 82,
      );
      if (mounted && images.isNotEmpty) {
        draft.addFiles(images.map((image) => File(image.path)).toList());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: const Text(
              'Could not open your photos. Check photo access and try again.',
            ),
          ),
        );
      }
    } finally {
      _pickingPhotos = false;
    }
  }
}

/// Latitude and longitude fields with "Current Location" and "Pick on Map".
/// The two are validated as a pair, so editing one revalidates the other
/// through [onEdited].
class ListingCoordinateFields extends ConsumerStatefulWidget {
  const ListingCoordinateFields({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.onEdited,
    this.outlined = false,
  });

  final TextEditingController latitude;
  final TextEditingController longitude;
  final VoidCallback onEdited;

  /// Outlined fields with a row of outlined buttons, rather than plain
  /// fields with raised buttons.
  final bool outlined;

  @override
  ConsumerState<ListingCoordinateFields> createState() =>
      _ListingCoordinateFieldsState();
}

class _ListingCoordinateFieldsState
    extends ConsumerState<ListingCoordinateFields> {
  bool _locating = false;

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    final oldLat = widget.latitude.text, oldLng = widget.longitude.text;
    setState(() => _locating = true);
    final position = await requestMapLocation(context, ref);
    if (!mounted) return;
    setState(() => _locating = false);
    // Coordinates typed while locating win over the device's position.
    if (position != null &&
        widget.latitude.text == oldLat &&
        widget.longitude.text == oldLng) {
      widget.latitude.text = position.latitude.toString();
      widget.longitude.text = position.longitude.toString();
    }
  }

  Future<void> _pickOnMap() async {
    final LatLng? result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LocationPickerScreen(
          initialLatitude: double.tryParse(widget.latitude.text),
          initialLongitude: double.tryParse(widget.longitude.text),
        ),
      ),
    );
    if (mounted && result != null) {
      widget.latitude.text = result.latitude.toString();
      widget.longitude.text = result.longitude.toString();
    }
  }

  Widget _field(bool latitude) {
    final own = latitude ? widget.latitude : widget.longitude;
    final other = latitude ? widget.longitude : widget.latitude;
    final label = latitude ? 'Latitude' : 'Longitude';
    return TextFormField(
      autovalidateMode: AutovalidateMode.onUserInteraction,
      controller: own,
      onChanged: (_) => widget.onEdited(),
      validator: (value) =>
          mapCoordinateError(value, other.text, latitude: latitude),
      decoration: InputDecoration(
        labelText: label,
        border: widget.outlined ? const OutlineInputBorder() : null,
      ),
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locate = _locating ? null : _useCurrentLocation;
    final pick = _locating ? null : _pickOnMap;
    final locateLabel = Text(_locating ? 'Locating…' : 'Current Location');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _field(true)),
            const SizedBox(width: 16),
            Expanded(child: _field(false)),
          ],
        ),
        if (widget.outlined) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.my_location),
                  label: locateLabel,
                  onPressed: locate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.map),
                  label: const Text('Pick on Map'),
                  onPressed: pick,
                ),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.my_location),
                onPressed: locate,
                label: locateLabel,
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.map),
                onPressed: pick,
                label: const Text('Pick on Map'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
