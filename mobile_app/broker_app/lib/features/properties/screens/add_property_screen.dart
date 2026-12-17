import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/media/photo_capabilities.dart';
import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_photo_editor.dart';
import 'package:broker_app/core/widgets/listing_wizard_steps.dart';
import 'package:broker_app/core/widgets/listing_wizard_widgets.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:broker_app/features/properties/providers/property_management_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/land_plot_area.dart';
import '../models/property_listing_draft.dart';
import '../models/property_listing_form.dart';
import '../providers/owner_property_provider.dart';

class AddPropertyScreen extends ConsumerStatefulWidget {
  const AddPropertyScreen({super.key, this.property});

  final Property? property;

  @override
  ConsumerState<AddPropertyScreen> createState() => _AddPropertyScreenState();
}

class _AddPropertyScreenState extends ConsumerState<AddPropertyScreen>
    with ListingWizardSteps {
  ListingOrganization? _organization;
  bool _saving = false, _saved = false;
  late final List<String> _initialDraft;
  late final Listenable _draftChanges;
  late final ListingPhotoDraft _photos;

  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();
  final _sizeController = TextEditingController();
  final _houseAgeController = TextEditingController();
  final _details = <String, TextEditingController>{
    for (final key in PropertyListingForm.managedKeys)
      key: TextEditingController(),
  };

  String _type = 'house';
  String _category = 'sale';
  String _currency = 'UGX';
  String _sizeUnit = 'sqft';
  DateTime? _availableFrom;
  final List<String> _selectedAmenities = [];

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

  /// What has been entered so far, for validation and saving.
  PropertyListingDraft get _draft => PropertyListingDraft(
    type: _type,
    category: _category,
    currency: _currency,
    sizeUnit: _sizeUnit,
    title: _titleController.text,
    price: _priceController.text,
    description: _descriptionController.text,
    address: _addressController.text,
    city: _cityController.text,
    country: _countryController.text,
    latitude: _latitudeController.text,
    longitude: _longitudeController.text,
    size: _sizeController.text,
    houseAge: _houseAgeController.text,
    availableFrom: _availableFrom,
    amenities: _selectedAmenities,
    details: _details.map((key, value) => MapEntry(key, value.text)),
  );

  @override
  bool get wizardBusy => _saving;

  @override
  void initState() {
    super.initState();
    final start = PropertyListingDraft.from(widget.property);
    _titleController.text = start.title;
    _priceController.text = start.price;
    _descriptionController.text = start.description;
    _addressController.text = start.address;
    _cityController.text = start.city;
    _countryController.text = start.country;
    _latitudeController.text = start.latitude;
    _longitudeController.text = start.longitude;
    _sizeController.text = start.size;
    _houseAgeController.text = start.houseAge;
    for (final entry in start.details.entries) {
      _details[entry.key]!.text = entry.value;
    }
    _type = start.type;
    _category = start.category;
    _currency = start.currency;
    _sizeUnit = start.sizeUnit;
    _availableFrom = start.availableFrom;
    _selectedAmenities.addAll(start.amenities);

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

  @override
  void dispose() {
    _photos.dispose();
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Future<void> submitListing() async {
    if (_saving || ref.read(propertyManagementProvider).isLoading) return;
    final draft = _draft;
    final invalidStep = draft.invalidStep() ?? _firstFailingStep();
    if (invalidStep != null) {
      showInvalidStep(invalidStep);
      return;
    }

    setState(() => _saving = true);
    try {
      final data = draft.toPayload(
        existingMetadata: widget.property?.metadata ?? {},
        organizationId: widget.property == null ? _organization?.id : null,
      );
      final notifier = ref.read(propertyManagementProvider.notifier);
      final property = widget.property != null
          ? await notifier.updateProperty(
              widget.property!.id,
              data,
              photoDraft: _photos,
            )
          : await notifier.createProperty(data, photoDraft: _photos);

      if (!mounted) return;
      if (property != null) {
        _saved = true;
        ref.invalidate(ownerPropertiesProvider);
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.success(
            content: Text(
              widget.property != null ? 'Property updated.' : 'Property added.',
            ),
          ),
        );
        if (draft.needsRooms) {
          context.pushReplacement(
            AppRoutes.propertyRooms(property.id),
            extra: property,
          );
        } else {
          Navigator.pop(context);
        }
      } else {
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

  /// Mounted steps may hold field rules the draft does not repeat.
  int? _firstFailingStep() {
    for (var step = 0; step < stepKeys.length; step++) {
      if (stepKeys[step].currentState?.validate() == false) return step;
    }
    return null;
  }

  Widget _detailField(ListingField field) {
    final controller = _details[field.key]!;
    final label = '${field.label}${field.required ? ' *' : ' (optional)'}';
    return Padding(
      key: ValueKey('detail-${field.key}-${_draft.asset}-$_category'),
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
    final steps = _getSteps(_draft);

    return ListingDraftGuard(
      changes: _draftChanges,
      discardNotice: _photos.error != null
          ? 'This listing may already contain saved changes or photos. Leaving discards only unfinished changes.'
          : null,
      hasChanges: () => !_saved && !listEquals(_initialDraft, _draftValues()),
      isSaving: isLoading,
      onPreviousStep: currentStep == 0 ? null : () => goToStep(currentStep - 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.property != null ? 'Edit Property' : 'Add Property',
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (currentStep + 1) / steps.length,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
            ),
          ),
        ),
        body: AbsorbPointer(
          absorbing: isLoading,
          child: PageView(
            controller: pageController,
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
                  onRetry: submitListing,
                  isSaving: isLoading,
                ),
                ListingWizardFooter(
                  step: currentStep,
                  steps: 5,
                  label: const [
                    'Property type',
                    'Location',
                    'Details',
                    'Photos',
                    'Title & price',
                  ][currentStep],
                  isEditing: widget.property != null,
                  isSaving: isLoading,
                  onBack: isLoading || changingStep
                      ? null
                      : () => goToStep(currentStep - 1),
                  onContinue: isLoading || changingStep ? null : continueWizard,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _getSteps(PropertyListingDraft draft) {
    return [
      // Step 1: Type
      _buildStepWrapper(
        title: 'Property Type',
        subtitle: 'What kind of property are you listing?',
        formKey: stepKeys[0],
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
              _category = PropertyListingDraft.categoryFor(_type, _category);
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
              draft.fields.firstWhere((field) => field.key == 'asset_type'),
            ),
          ],
        ],
      ),
      // Step 2: Location
      _buildStepWrapper(
        title: 'Location',
        subtitle: 'Where is your property located?',
        formKey: stepKeys[1],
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
          ListingCoordinateFields(
            latitude: _latitudeController,
            longitude: _longitudeController,
            onEdited: () =>
                stepKeys[currentStep].currentState?.revalidateEdited(),
          ),
        ],
      ),
      // Step 3: Basics
      _buildStepWrapper(
        title: 'Basics',
        subtitle: 'Tell us a bit about the property.',
        formKey: stepKeys[2],
        children: [
          ...draft.fields
              .where((field) => field.key != 'asset_type')
              .map(_detailField),
          Row(
            children: [
              Expanded(
                flex: 1,
                child: TextFormField(
                  controller: _sizeController,
                  decoration: InputDecoration(
                    labelText: draft.isLand
                        ? 'Plot area *'
                        : 'Floor area (optional)',
                    errorMaxLines: 4,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) => _draft.sizeError(v),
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
          if (LandPlotArea.applies(_countryController.text, draft.asset))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                LandPlotArea.guidance(_sizeUnit),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (!draft.isLand) ...[
            const SizedBox(height: 16),
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: _houseAgeController,
              decoration: const InputDecoration(
                labelText: 'Building age (years, optional)',
              ),
              validator: PropertyListingDraft.houseAgeError,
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
          if (draft.amenityChoices.isNotEmpty) ...[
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
              children: draft.amenityChoices.map((amenity) {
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
        formKey: stepKeys[3],
        children: [
          ListingPhotoEditor(draft: _photos, onAdd: () => pickPhotos(_photos)),
        ],
      ),
      // Step 5: Price & Title
      _buildStepWrapper(
        title: 'Title & Price',
        subtitle: 'Final touches for your property.',
        formKey: stepKeys[4],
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
                  decoration: InputDecoration(labelText: draft.priceLabel),
                  keyboardType: TextInputType.text,
                  validator: PropertyListingDraft.priceError,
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
