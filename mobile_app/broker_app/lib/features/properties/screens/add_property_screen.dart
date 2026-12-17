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
import '../models/property_listing_form.dart';
import '../models/land_plot_area.dart';
import '../providers/owner_property_provider.dart';
import '../models/property_amenities.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';

import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:broker_app/features/properties/screens/manage_rooms_screen.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/providers/property_management_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

class AddPropertyScreen extends ConsumerStatefulWidget {
  const AddPropertyScreen({super.key, this.property});

  final Property? property;

  @override
  ConsumerState<AddPropertyScreen> createState() => _AddPropertyScreenState();
}

class _AddPropertyScreenState extends ConsumerState<AddPropertyScreen> {
  ListingOrganization? _organization;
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
    _sizeController,
    _houseAgeController,
    ..._details.values,
  ];
  List<String> _draftValues() => [
    ..._controllers.map((c) => c.text),
    _type,
    _category,
    _currency,
    _sizeUnit,
    _availableFrom?.toIso8601String() ?? '',
    _organization?.id ?? '',
    ..._selectedAmenities.map((a) => 'amenity:$a'),
    ..._photos.signature,
  ];
  // Controllers
  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  bool _locating = false;
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();

  final _sizeController = TextEditingController();
  final _houseAgeController = TextEditingController();

  final _details = <String, TextEditingController>{
    for (final key in PropertyListingForm.managedKeys)
      key: TextEditingController(),
  };
  Map<String, String> get _detailValues =>
      _details.map((key, value) => MapEntry(key, value.text));
  String get _asset => PropertyListingForm.assetType(_type, _detailValues);
  List<ListingField> get _fields =>
      PropertyListingForm.fields(_type, _category, _detailValues);

  // State
  String _type = 'house';
  String _category = 'sale';
  String _currency = 'UGX';
  String _sizeUnit = 'sqft';
  DateTime? _availableFrom;
  late final ListingPhotoDraft _photos;
  bool _pickingImages = false;
  final ImagePicker _picker = ImagePicker();

  final List<String> _selectedAmenities = [];

  List<String> get _availableAmenities =>
      PropertyAmenities.listing(_asset, _category);

  @override
  void initState() {
    super.initState();
    if (widget.property != null) {
      final p = widget.property!;
      _titleController.text = p.title;
      _priceController.text = p.price?.toString() ?? '';
      if (p.category == 'rent' &&
          ['weekly', 'yearly'].contains(p.metadata?['rent_period'])) {
        // Ask for a monthly amount rather than relabeling old rent.
        _priceController.clear();
      }
      _descriptionController.text = p.description ?? '';
      _addressController.text = p.address ?? '';
      _cityController.text = p.city ?? '';
      _countryController.text = p.country ?? '';
      _latitudeController.text = p.latitude?.toString() ?? '';
      _longitudeController.text = p.longitude?.toString() ?? '';
      _type = p.type ?? 'house';
      _category = p.category ?? 'sale';
      if (_type == 'bank_property') _category = 'sale';
      if (_type == 'rental') _category = 'rent';
      _currency = p.currency ?? 'UGX';

      _sizeController.text = p.size?.toString() ?? '';
      _sizeUnit = p.sizeUnit ?? 'sqft';
      _houseAgeController.text = p.houseAge?.toString() ?? '';
      _availableFrom = p.availableFrom;
      for (final entry in _details.entries) {
        entry.value.text = p.metadata?[entry.key]?.toString() ?? '';
      }

      if (p.amenities != null) {
        _selectedAmenities.addAll(p.amenities!);
      }
    }
    _photos = ListingPhotoDraft(
      listingId: widget.property?.id,
      existing: [
        for (final image in widget.property?.gallery ?? [])
          PhotoReceipt(
            image.id ?? '',
            image.url ?? '',
            thumbnail: image.thumbnailUrl,
          ),
      ],
    );
    ref.listenManual(photoOrderingProvider, (_, next) {
      next.whenData(_photos.supportOrdering);
    }, fireImmediately: true);
    _initialDraft = _draftValues();
    _draftChanges = Listenable.merge([..._controllers, _photos.edits]);
  }

  double? _parsePrice(String value) =>
      parseListingAmount(value, allowSuffix: true);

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
    _titleController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _countryController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _sizeController.dispose();
    _houseAgeController.dispose();
    for (final controller in _details.values) {
      controller.dispose();
    }
    _pageController.dispose();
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

  int _currentStep = 0;
  final PageController _pageController = PageController();
  final List<GlobalKey<FieldScopeState>> _formKeys = [
    GlobalKey<FieldScopeState>(),
    GlobalKey<FieldScopeState>(),
    GlobalKey<FieldScopeState>(),
    GlobalKey<FieldScopeState>(),
    GlobalKey<FieldScopeState>(),
  ];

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
    if (_saving || ref.read(propertyManagementProvider).isLoading) return;
    // Check controllers as well as mounted forms: earlier wizard pages may be disposed.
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
        'category': _category,
        'currency': _currency,
        'price': _parsePrice(_priceController.text) ?? 0,
        'description': _descriptionController.text.trim(),
        'address': _addressController.text.trim(),
        'city': _cityController.text.trim(),
        'country': _countryController.text.trim(),
        if (widget.property == null && _organization != null)
          'organization': _organization!.id,
        'latitude': double.tryParse(_latitudeController.text),
        'longitude': double.tryParse(_longitudeController.text),
        'amenities': PropertyAmenities.clean(_asset, _selectedAmenities),
        'metadata': PropertyListingForm.metadata(
          _type,
          _category,
          widget.property?.metadata ?? {},
          _detailValues,
        ),
        'size': double.tryParse(_sizeController.text),
        'size_unit': _sizeUnit,
        'house_age': _asset == 'land'
            ? null
            : int.tryParse(_houseAgeController.text),
        'available_from': _category == 'rent'
            ? _availableFrom?.toIso8601String()
            : null,
      };

      final Property? property;
      final notifier = ref.read(propertyManagementProvider.notifier);

      if (widget.property != null) {
        property = await notifier.updateProperty(
          widget.property!.id,
          data,
          photoDraft: _photos,
        );
      } else {
        property = await notifier.createProperty(data, photoDraft: _photos);
      }

      final success = property != null;

      if (mounted && success) {
        _saved = true;
        ref.invalidate(ownerPropertiesProvider);
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.success(
            content: Text(
              widget.property != null ? "Property updated." : "Property added.",
            ),
          ),
        );
        if (_asset != 'land' && (_type == 'apartment' || _category == 'rent')) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => ManageRoomsScreen(property: property!),
            ),
          );
        } else {
          Navigator.pop(context);
        }
      } else if (mounted) {
        final error = ref.read(propertyManagementProvider).error;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: Text(
              'Could not save this property. ${ApiErrorHandler.getErrorMessage(error)} Your changes are still here.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  int? _invalidStep() {
    if (_type == 'bank_property' &&
        !PropertyListingForm.assetTypes.contains(_detailValues['asset_type'])) {
      return 0;
    }
    if (_cityController.text.trim().isEmpty ||
        _countryController.text.trim().isEmpty ||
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
    final size = double.tryParse(_sizeController.text);
    if (LandPlotArea.validate(
              _sizeController.text,
              country: _countryController.text,
              asset: _asset,
              unit: _sizeUnit,
            ) !=
            null ||
        (_asset == 'land' && size == null) ||
        (_sizeController.text.trim().isNotEmpty &&
            (size == null || !size.isFinite || size <= 0)) ||
        _fields.any(
          (field) => field.validate(_detailValues[field.key]) != null,
        ) ||
        (_asset != 'land' &&
            _houseAgeController.text.isNotEmpty &&
            (int.tryParse(_houseAgeController.text) == null ||
                int.parse(_houseAgeController.text) < 0 ||
                int.parse(_houseAgeController.text) > 200))) {
      return 2;
    }
    if (_titleController.text.trim().isEmpty ||
        (_parsePrice(_priceController.text) ?? 0) <= 0) {
      return 4;
    }
    for (var step = 0; step < _formKeys.length; step++) {
      if (_formKeys[step].currentState?.validate() == false) return step;
    }
    return null;
  }

  Widget _detailField(ListingField field) {
    final controller = _details[field.key]!;
    final label = '${field.label}${field.required ? ' *' : ' (optional)'}';
    return Padding(
      key: ValueKey('detail-${field.key}-$_asset-$_category'),
      padding: const EdgeInsets.only(bottom: 16),
      child: field.options.isNotEmpty
          ? DropdownButtonFormField<String>(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              initialValue: field.options.contains(controller.text)
                  ? controller.text
                  : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: label),
              items: field.options
                  .map(
                    (option) => DropdownMenuItem(
                      value: option,
                      child: Text(PropertyListingForm.label(option)),
                    ),
                  )
                  .toList(),
              validator: field.validate,
              onChanged: (value) =>
                  setState(() => controller.text = value ?? ''),
            )
          : TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: controller,
              decoration: InputDecoration(
                labelText: label,
                hintText: field.date ? 'YYYY-MM-DD' : null,
              ),
              keyboardType: field.numeric
                  ? TextInputType.numberWithOptions(decimal: !field.integer)
                  : field.date
                  ? TextInputType.datetime
                  : TextInputType.text,
              validator: field.validate,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(
      propertyManagementProvider.select((state) => state.isLoading),
    );
    final isLoading = loading || _saving;
    final colorScheme = Theme.of(context).colorScheme;
    final steps = _getSteps();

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
          title: Text(
            widget.property != null ? 'Edit Property' : 'Add Property',
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (_currentStep + 1) / steps.length,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
            ),
          ),
        ),
        body: AbsorbPointer(
          absorbing: isLoading,
          child: PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: steps,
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
                    'Property type',
                    'Location',
                    'Details',
                    'Photos',
                    'Title & price',
                  ][_currentStep],
                  isEditing: widget.property != null,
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

  List<Widget> _getSteps() {
    return [
      // Step 1: Type
      _buildStepWrapper(
        title: 'Property Type',
        subtitle: 'What kind of property are you listing?',
        formKey: _formKeys[0],
        children: [
          if (widget.property == null && _photos.listingId == null)
            ListingOwnerField(
              value: _organization,
              onChanged: (value) => setState(() => _organization = value),
            ),
          DropdownButtonFormField<String>(
            key: ValueKey('type-$_type'),
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Property Type *'),
            items: const [
              DropdownMenuItem(value: 'house', child: Text('House')),
              DropdownMenuItem(value: 'land', child: Text('Land')),
              DropdownMenuItem(value: 'apartment', child: Text('Apartment')),
              DropdownMenuItem(value: 'commercial', child: Text('Commercial')),
              DropdownMenuItem(value: 'office', child: Text('Office')),
              DropdownMenuItem(value: 'studio', child: Text('Studio')),
              DropdownMenuItem(value: 'warehouse', child: Text('Warehouse')),
              DropdownMenuItem(value: 'rental', child: Text('Rental')),
              DropdownMenuItem(value: 'hostel', child: Text('Hostel')),
              DropdownMenuItem(
                value: 'bank_property',
                child: Text('Bank-owned / Repossessed'),
              ),
            ],
            onChanged: (v) => setState(() {
              _type = v!;
              if (_type == 'bank_property') _category = 'sale';
              if (_type == 'rental') _category = 'rent';
            }),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('category-$_type-$_category'),
            initialValue: _category,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Listing Type *'),
            items: [
              if (_type != 'rental')
                const DropdownMenuItem(value: 'sale', child: Text('For Sale')),
              if (_type != 'bank_property')
                const DropdownMenuItem(value: 'rent', child: Text('For Rent')),
            ],
            onChanged: ['bank_property', 'rental'].contains(_type)
                ? null
                : (v) => setState(() => _category = v!),
          ),
          if (_type == 'bank_property') ...[
            const SizedBox(height: 16),
            _detailField(
              _fields.firstWhere((field) => field.key == 'asset_type'),
            ),
          ],
        ],
      ),
      // Step 2: Location
      _buildStepWrapper(
        title: 'Location',
        subtitle: 'Where is your property located?',
        formKey: _formKeys[1],
        children: [
          TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _cityController,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'City *'),
            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _countryController,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Country *'),
            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _addressController,
            decoration: const InputDecoration(labelText: 'Address'),
          ),
          const SizedBox(height: 16),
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
                  decoration: const InputDecoration(labelText: 'Latitude'),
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
                  decoration: const InputDecoration(labelText: 'Longitude'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.my_location),
                onPressed: _locating ? null : _getCurrentLocation,
                label: Text(_locating ? 'Locating…' : 'Current Location'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.map),
                onPressed: _locating ? null : _pickLocationOnMap,
                label: const Text('Pick on Map'),
              ),
            ],
          ),
        ],
      ),
      // Step 3: Basics
      _buildStepWrapper(
        title: 'Basics',
        subtitle: 'Tell us a bit about the property.',
        formKey: _formKeys[2],
        children: [
          ..._fields
              .where((field) => field.key != 'asset_type')
              .map(_detailField),
          Row(
            children: [
              Expanded(
                flex: 1,
                child: TextFormField(
                  controller: _sizeController,
                  decoration: InputDecoration(
                    labelText: _asset == 'land'
                        ? 'Plot area *'
                        : 'Floor area (optional)',
                    errorMaxLines: 4,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) => LandPlotArea.validate(
                    v,
                    country: _countryController.text,
                    asset: _asset,
                    unit: _sizeUnit,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 1,
                child: DropdownButtonFormField<String>(
                  initialValue: _sizeUnit,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Area unit',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                  iconSize: 20,
                  items: const [
                    DropdownMenuItem(value: 'sqft', child: Text('sqft')),
                    DropdownMenuItem(value: 'sqm', child: Text('sqm')),
                    DropdownMenuItem(value: 'acres', child: Text('acres')),
                    DropdownMenuItem(
                      value: 'hectares',
                      child: Text('hectares'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _sizeUnit = v!),
                ),
              ),
            ],
          ),
          if (LandPlotArea.applies(_countryController.text, _asset))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                LandPlotArea.guidance(_sizeUnit),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (_asset != 'land') ...[
            const SizedBox(height: 16),
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: _houseAgeController,
              decoration: const InputDecoration(
                labelText: 'Building age (years, optional)',
              ),
              validator: (v) => v == null || v.isEmpty
                  ? null
                  : (int.tryParse(v) == null ||
                            int.parse(v) < 0 ||
                            int.parse(v) > 200
                        ? 'Enter 0 to 200 years'
                        : null),
              keyboardType: TextInputType.number,
            ),
          ],
          if (_category == 'rent') ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            const Text(
              'Rental Specifics',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate:
                      _availableFrom != null &&
                          _availableFrom!.isAfter(DateTime.now())
                      ? _availableFrom
                      : DateTime.now(),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                );
                if (mounted && date != null) {
                  setState(() => _availableFrom = date);
                }
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Available From'),
                child: Text(
                  _availableFrom != null
                      ? '${_availableFrom!.year}-${_availableFrom!.month.toString().padLeft(2, '0')}-${_availableFrom!.day.toString().padLeft(2, '0')}'
                      : 'Select Date',
                ),
              ),
            ),
          ],
          if (_availableAmenities.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            const Text(
              'Amenities',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _availableAmenities.map((amenity) {
                final isSelected = _selectedAmenities.contains(amenity);
                return FilterChip(
                  label: Text(amenity),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedAmenities.add(amenity);
                      } else {
                        _selectedAmenities.remove(amenity);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],
        ],
      ),
      // Step 4: Gallery
      _buildStepWrapper(
        title: 'Photos',
        subtitle: 'Show off your property.',
        formKey: _formKeys[3],
        children: [ListingPhotoEditor(draft: _photos, onAdd: _pickImages)],
      ),
      // Step 5: Price & Title
      _buildStepWrapper(
        title: 'Title & Price',
        subtitle: 'Final touches for your property.',
        formKey: _formKeys[4],
        children: [
          TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _titleController,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Title *'),
            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _currency,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Currency *',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                  iconSize: 20,
                  items: const [
                    DropdownMenuItem(value: 'USD', child: Text('USD')),
                    DropdownMenuItem(value: 'UGX', child: Text('UGX')),
                    DropdownMenuItem(value: 'KES', child: Text('KES')),
                    DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                    DropdownMenuItem(value: 'GBP', child: Text('GBP')),
                  ],
                  onChanged: (v) => setState(() => _currency = v!),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 3,
                child: TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _priceController,
                  decoration: InputDecoration(
                    labelText:
                        '${_category == 'rent'
                            ? 'Rent per month'
                            : _detailValues['sale_method'] == 'auction' && _type == 'bank_property'
                            ? 'Reserve price'
                            : 'Asking price'} ($_currency) *',
                  ),
                  keyboardType: TextInputType.text,
                  validator: (v) {
                    if ((_parsePrice(v ?? '') ?? 0) <= 0) {
                      return 'Enter a positive amount (e.g. 500K)';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _descriptionController,
            decoration: const InputDecoration(labelText: 'Description'),
            maxLines: 3,
          ),
        ],
      ),
    ];
  }

  Widget _buildStepWrapper({
    required String title,
    required String subtitle,
    required GlobalKey<FieldScopeState> formKey,
    required List<Widget> children,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: FieldScope(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            ...children,
          ],
        ),
      ),
    );
  }
}
