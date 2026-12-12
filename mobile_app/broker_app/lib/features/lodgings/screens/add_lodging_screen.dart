import 'package:broker_app/core/widgets/listing_wizard_widgets.dart';
import 'package:broker_app/core/validation/listing_amount.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';

import 'package:broker_app/core/utils/image_helper.dart';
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
  final _formKeys = List.generate(5, (_) => GlobalKey<FormState>());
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
    ..._selectedImages.map((f) => 'new:${f.path}'),
    ..._existingImages.map((m) => 'existing:${m.id}:${m.url}'),
    ..._deletedImageIds.map((id) => 'deleted:$id'),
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
  final List<File> _selectedImages = [];
  final List<LodgingMedia> _existingImages = [];
  final List<String> _deletedImageIds = [];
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
      if (l.media != null) {
        _existingImages.addAll(l.media!);
      }
    } else {
      _totalRoomsController.text = '1';
    }
    _initialDraft = _draftValues();
    _draftChanges = Listenable.merge(_controllers);
  }

  Future<void> _pickImages() async {
    final List<XFile> images = await _picker.pickMultiImage(
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 82,
    );
    if (mounted && images.isNotEmpty) {
      setState(() {
        _selectedImages.addAll(images.map((xFile) => File(xFile.path)));
      });
    }
  }

  void _removeImage(int index) {
    setState(() {
      _selectedImages.removeAt(index);
    });
  }

  void _removeExistingImage(int index) {
    setState(() {
      final image = _existingImages.removeAt(index);
      if (image.id != null) {
        _deletedImageIds.add(image.id!.toString());
      }
    });
  }

  @override
  void dispose() {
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete the required details.')),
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
          newImages: _selectedImages,
          deletedImageIds: _deletedImageIds,
        );
      } else {
        success = await notifier.createLodging(data, images: _selectedImages);
      }

      if (mounted && success) {
        _saved = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.lodging != null
                  ? 'Lodging updated successfully'
                  : 'Lodging created successfully',
            ),
          ),
        );
        Navigator.pop(context);
      } else if (mounted) {
        final error = ref.read(lodgingManagementProvider).error;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not save this lodging. ${error ?? 'Please try again.'} Your changes are still here.',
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
                Form(
                  key: _formKeys[i],
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: steps[i],
                ),
            ],
          ),
        ),
        bottomNavigationBar: ListingWizardFooter(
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
        if (widget.lodging == null)
          ListingOwnerField(
            value: _organization,
            onChanged: (value) => setState(() => _organization = value),
          ),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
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
          controller: _countryController,
          decoration: const InputDecoration(
            labelText: 'Country',
            border: OutlineInputBorder(),
          ),
          validator: _required,
        ),
        const SizedBox(height: 16),
        TextFormField(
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
                controller: _latitudeController,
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
                controller: _longitudeController,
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

  Widget _buildStep4Photos() {
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Add some photos of your place',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'You can add more or make changes later.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ..._existingImages.asMap().entries.map((entry) {
              final index = entry.key;
              final image = entry.value;
              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      ImageHelper.fixUrl(image.thumbUrl ?? image.url),
                      width: 100,
                      height: 100,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        width: 100,
                        height: 100,
                        color: Colors.grey[300],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: GestureDetector(
                      onTap: () => _removeExistingImage(index),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
            ..._selectedImages.asMap().entries.map((entry) {
              final index = entry.key;
              final file = entry.value;
              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      file,
                      width: 100,
                      height: 100,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: GestureDetector(
                      onTap: () => _removeImage(index),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
            InkWell(
              onTap: _pickImages,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: colorScheme.outlineVariant,
                    style: BorderStyle.solid,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 32,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(height: 4),
                    Text('Add', style: TextStyle(color: colorScheme.primary)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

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
