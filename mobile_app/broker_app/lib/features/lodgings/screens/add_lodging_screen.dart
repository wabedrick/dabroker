import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/media/photo_capabilities.dart';
import 'package:broker_app/core/widgets/listing_photo_editor.dart';
import 'package:broker_app/core/widgets/listing_wizard_widgets.dart';
import 'package:broker_app/core/validation/listing_amount.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';

import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/providers/lodging_management_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

class AddLodgingScreen extends ConsumerStatefulWidget {
  const AddLodgingScreen({super.key, this.lodging});

  final Lodging? lodging;

  @override
  ConsumerState<AddLodgingScreen> createState() => _AddLodgingScreenState();
}

class _AddLodgingScreenState extends ConsumerState<AddLodgingScreen> {
  ListingOrganization? _organization;
  final _formKeys = List.generate(5, (_) => GlobalKey<FieldScopeState>());
  bool _saving = false, _changingStep = false, _saved = false;
  late final List<String> _initialDraft;
  late final Listenable _draftChanges;
  List<TextEditingController> get _controllers => [
    _titleController,
    _priceController,
    _descriptionController,
    _addressController,
    _cityController,
    _countryController,
    _latitudeController,
    _longitudeController,
    _maxGuestsController,
    _totalRoomsController,
  ];
  List<String> _draftValues() => [
    ..._controllers.map((c) => c.text),
    _type,
    _currency,
    _organization?.id ?? '',
    ..._photos.signature,
  ];
  final _typeFieldKey = GlobalKey<FormFieldState<String>>();

  // Controllers
  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  final _maxGuestsController = TextEditingController();
  final _totalRoomsController = TextEditingController();
  bool _locating = false;
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();

  // State
  String _type = 'hotel';
  String _currency = 'UGX';
  late final ListingPhotoDraft _photos;
  bool _pickingImages = false;
  final ImagePicker _picker = ImagePicker();

  final PageController _pageController = PageController();
  int _currentStep = 0;

  @override
  void initState() {
    super.initState();
    if (widget.lodging != null) {
      final l = widget.lodging!;
      _titleController.text = l.title;
      _priceController.text = l.pricePerNight?.toString() ?? '';
      _descriptionController.text = l.description ?? '';
      _addressController.text = l.address ?? '';
      _cityController.text = l.city ?? '';
      _countryController.text = l.country ?? '';
      _maxGuestsController.text = l.maxGuests?.toString() ?? '';
      _totalRoomsController.text = l.totalRooms?.toString() ?? '1';
      _latitudeController.text = l.latitude?.toString() ?? '';
      _longitudeController.text = l.longitude?.toString() ?? '';
      if ([
        'hostel',
        'hostels',
        'apartment',
        'apartments',
        'furnished_apartment',
        'furnished-apartment',
      ].contains(l.type)) {
        _type = '';
      } else {
        _type = l.type == 'guesthouse' ? 'guest_house' : l.type ?? 'hotel';
      }
      _currency = l.currency ?? 'UGX';
    } else {
      _totalRoomsController.text = '1';
    }
    _photos = ListingPhotoDraft(
      listingId: widget.lodging?.id,
      existing: [
        for (final image in widget.lodging?.media ?? [])
          PhotoReceipt(image.id!, image.url, thumbnail: image.thumbUrl),
      ],
    );
    ref.listenManual(photoOrderingProvider, (_, next) {
      next.whenData(_photos.supportOrdering);
    }, fireImmediately: true);
    _initialDraft = _draftValues();
    _draftChanges = Listenable.merge([..._controllers, _photos.edits]);
  }

  Future<void> _pickImages() async {
    if (_pickingImages || _saving) return;
    _pickingImages = true;
    try {
      final images = await _picker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 82,
      );
      if (mounted && images.isNotEmpty) {
        _photos.addFiles(images.map((image) => File(image.path)).toList());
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
      _pickingImages = false;
    }
  }

  @override
  void dispose() {
    _photos.dispose();
    _pageController.dispose();
    _titleController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _countryController.dispose();
    _maxGuestsController.dispose();
    _totalRoomsController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    if (_locating) return;
    final oldLat = _latitudeController.text, oldLng = _longitudeController.text;
    setState(() => _locating = true);
    final position = await requestMapLocation(context, ref);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (position != null &&
          _latitudeController.text == oldLat &&
          _longitudeController.text == oldLng) {
        _latitudeController.text = position.latitude.toString();
        _longitudeController.text = position.longitude.toString();
      }
    });
  }

  Future<void> _pickLocationOnMap() async {
    final double? lat = double.tryParse(_latitudeController.text);
    final double? lng = double.tryParse(_longitudeController.text);

    final LatLng? result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            LocationPickerScreen(initialLatitude: lat, initialLongitude: lng),
      ),
    );

    if (mounted && result != null) {
      setState(() {
        _latitudeController.text = result.latitude.toString();
        _longitudeController.text = result.longitude.toString();
      });
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;
  String? _count(String? value) => (int.tryParse(value?.trim() ?? '') ?? 0) < 1
      ? 'Enter a whole number of at least 1'
      : null;
  String? _priceError(String? value) {
    final amount = parseListingAmount(value ?? '');
    return amount == null || amount < 0
        ? 'Enter a valid nightly rate of 0 or more'
        : null;
  }

  int? _invalidStep() {
    if (!const [
      'hotel',
      'guest_house',
      'lodge',
      'resort',
      'villa',
      'cabin',
      'campsite',
      'bnb',
    ].contains(_type)) {
      return 0;
    }
    if (_required(_countryController.text) != null ||
        _required(_cityController.text) != null ||
        mapCoordinateError(
              _latitudeController.text,
              _longitudeController.text,
              latitude: true,
            ) !=
            null ||
        mapCoordinateError(
              _longitudeController.text,
              _latitudeController.text,
              latitude: false,
            ) !=
            null) {
      return 1;
    }
    if (_count(_totalRoomsController.text) != null ||
        _count(_maxGuestsController.text) != null ||
        _required(_descriptionController.text) != null) {
      return 2;
    }
    if (_required(_titleController.text) != null ||
        _titleController.text.trim().length > 255 ||
        _priceError(_priceController.text) != null) {
      return 4;
    }
    return null;
  }

  Future<void> _goToStep(int step) async {
    if (_changingStep || _saving || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _currentStep = step;
      _changingStep = true;
    });
    try {
      if (MediaQuery.disableAnimationsOf(context)) {
        _pageController.jumpToPage(step);
      } else {
        await _pageController.animateToPage(
          step,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
        );
      }
    } finally {
      if (mounted) setState(() => _changingStep = false);
    }
  }

  void _continue() {
    if (_changingStep || _saving) return;
    if (_formKeys[_currentStep].currentState?.validate() != true) {
      revealListingError(_formKeys[_currentStep]);
      return;
    }
    if (_currentStep == 4) {
      _submit();
    } else {
      _goToStep(_currentStep + 1);
    }
  }

  Future<void> _submit() async {
    if (_saving || ref.read(lodgingManagementProvider).isLoading) return;
    final invalidStep = _invalidStep();
    if (invalidStep != null) {
      setState(() {
        _currentStep = invalidStep;
      });
      _pageController.jumpToPage(invalidStep);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _formKeys[invalidStep].currentState?.validate();
        revealListingError(_formKeys[invalidStep]);
      });
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text('Please complete the required details.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final data = {
        'title': _titleController.text.trim(),
        'type': _type,
        'currency': _currency,
        'price_per_night': parseListingAmount(_priceController.text),
        'max_guests': int.tryParse(_maxGuestsController.text),
        'total_rooms': int.tryParse(_totalRoomsController.text),
        'description': _descriptionController.text.trim(),
        'address': _addressController.text.trim(),
        'city': _cityController.text.trim(),
        'country': _countryController.text.trim(),
        if (widget.lodging == null && _organization != null)
          'organization': _organization!.id,
        'latitude': double.tryParse(_latitudeController.text),
        'longitude': double.tryParse(_longitudeController.text),
        'amenities': widget.lodging?.amenities ?? [],
      };

      final notifier = ref.read(lodgingManagementProvider.notifier);
      bool success;

      if (widget.lodging != null) {
        success = await notifier.updateLodging(
          widget.lodging!.id,
          data,
          photoDraft: _photos,
        );
      } else {
        success = await notifier.createLodging(data, photoDraft: _photos);
      }

      if (mounted && success) {
        _saved = true;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.success(
            content: Text(
              widget.lodging != null ? "Lodging updated." : "Lodging added.",
            ),
          ),
        );
        Navigator.pop(context);
      } else if (mounted) {
        final error = ref.read(lodgingManagementProvider).error;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: Text(
              'Could not save this lodging. ${ApiErrorHandler.getErrorMessage(error)} Your changes are still here.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(
      lodgingManagementProvider.select((state) => state.isLoading),
    );
    final isLoading = _saving || loading;
    final steps = [
      _buildStep1Type(),
      _buildStep2Location(),
      _buildStep3Details(),
      _buildStep4Photos(),
      _buildStep5NamePrice(),
    ];
    return ListingDraftGuard(
      changes: _draftChanges,
      discardNotice: _photos.error != null
          ? 'This listing may already contain saved changes or photos. Leaving discards only unfinished changes.'
          : null,
      hasChanges: () => !_saved && !listEquals(_initialDraft, _draftValues()),
      isSaving: isLoading,
      onPreviousStep: _currentStep == 0
          ? null
          : () => _goToStep(_currentStep - 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.lodging != null ? 'Edit Lodging' : 'Add Lodging'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(value: (_currentStep + 1) / 5),
          ),
        ),
        body: AbsorbPointer(
          absorbing: isLoading,
          child: PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < steps.length; i++)
                FieldScope(key: _formKeys[i], child: steps[i]),
            ],
          ),
        ),
        bottomNavigationBar: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .5,
          ),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListingPhotoSaveStatus(
                  draft: _photos,
                  onRetry: _submit,
                  isSaving: isLoading,
                ),
                ListingWizardFooter(
                  step: _currentStep,
                  steps: 5,
                  label: const [
                    'Lodging type',
                    'Location',
                    'Details',
                    'Photos',
                    'Title & price',
                  ][_currentStep],
                  isEditing: widget.lodging != null,
                  isSaving: isLoading,
                  onBack: isLoading || _changingStep
                      ? null
                      : () => _goToStep(_currentStep - 1),
                  onContinue: isLoading || _changingStep ? null : _continue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Type() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'What kind of place will you host?',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        if (widget.lodging == null && _photos.listingId == null)
          ListingOwnerField(
            value: _organization,
            onChanged: (value) => setState(() => _organization = value),
          ),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          key: _typeFieldKey,
          isExpanded: true,
          initialValue: _type.isEmpty ? null : _type,
          decoration: const InputDecoration(
            labelText: 'Property Type',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'hotel', child: Text('Hotel')),
            DropdownMenuItem(value: 'guest_house', child: Text('Guest House')),
            DropdownMenuItem(value: 'lodge', child: Text('Lodge')),
            DropdownMenuItem(value: 'resort', child: Text('Resort')),
            DropdownMenuItem(value: 'villa', child: Text('Villa')),
            DropdownMenuItem(value: 'cabin', child: Text('Cabin')),
            DropdownMenuItem(value: 'campsite', child: Text('Campsite')),
            DropdownMenuItem(value: 'bnb', child: Text('Bed & Breakfast')),
          ],
          validator: (value) => value == null || value.isEmpty
              ? 'Select a lodging type; apartments and hostels belong under Properties'
              : null,
          onChanged: (v) => setState(() => _type = v!),
        ),
      ],
    );
  }

  Widget _buildStep2Location() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Where is your place located?',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 24),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _countryController,
          decoration: const InputDecoration(
            labelText: 'Country',
            border: OutlineInputBorder(),
          ),
          validator: _required,
        ),
        const SizedBox(height: 16),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _cityController,
          decoration: const InputDecoration(
            labelText: 'City',
            border: OutlineInputBorder(),
          ),
          validator: _required,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _addressController,
          decoration: const InputDecoration(
            labelText: 'Street address',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 24),
        Text('Map Pin', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _latitudeController,
                // Latitude and longitude are validated as a pair.
                onChanged: (_) =>
                    _formKeys[_currentStep].currentState?.revalidateEdited(),
                validator: (value) => mapCoordinateError(
                  value,
                  _longitudeController.text,
                  latitude: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Latitude',
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _longitudeController,
                // Latitude and longitude are validated as a pair.
                onChanged: (_) =>
                    _formKeys[_currentStep].currentState?.revalidateEdited(),
                validator: (value) => mapCoordinateError(
                  value,
                  _latitudeController.text,
                  latitude: false,
                ),
                decoration: const InputDecoration(
                  labelText: 'Longitude',
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.my_location),
                label: Text(_locating ? 'Locating…' : 'Current Location'),
                onPressed: _locating ? null : _getCurrentLocation,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.map),
                label: const Text('Pick on Map'),
                onPressed: _locating ? null : _pickLocationOnMap,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3Details() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Share some basics about your place',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _totalRoomsController,
                decoration: const InputDecoration(
                  labelText: 'Total Rooms',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                validator: _count,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _maxGuestsController,
                validator: _count,
                decoration: const InputDecoration(
                  labelText: 'Guests per room',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Describe your place',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _descriptionController,
          validator: _required,
          decoration: const InputDecoration(
            labelText: 'Description',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
          maxLines: 5,
        ),
      ],
    );
  }

  Widget _buildStep4Photos() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text('Photos', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 16),
      ListingPhotoEditor(draft: _photos, onAdd: _pickImages),
    ],
  );

  Widget _buildStep5NamePrice() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Now, let\'s give your place a title',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'Short titles work best. Have fun with it—you can always change it later.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _titleController,
          decoration: const InputDecoration(
            labelText: 'Title',
            border: OutlineInputBorder(),
          ),
          maxLength: 255,
          validator: _required,
        ),
        const SizedBox(height: 32),
        Text(
          'Now, set your price',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              flex: 1,
              child: DropdownButtonFormField<String>(
                initialValue: _currency,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Currency',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final currency in {
                    'UGX',
                    'USD',
                    'KES',
                    'EUR',
                    'GBP',
                    _currency,
                  })
                    DropdownMenuItem(value: currency, child: Text(currency)),
                ],
                onChanged: (v) => setState(() => _currency = v!),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _priceController,
                decoration: const InputDecoration(
                  labelText: 'Price per night',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
                keyboardType: TextInputType.number,
                validator: _priceError,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
