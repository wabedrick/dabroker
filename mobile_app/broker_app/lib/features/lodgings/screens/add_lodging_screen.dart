import 'package:broker_app/core/media/photo_capabilities.dart';
import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_photo_editor.dart';
import 'package:broker_app/core/widgets/listing_wizard_steps.dart';
import 'package:broker_app/core/widgets/listing_wizard_widgets.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/models/lodging_listing_draft.dart';
import 'package:broker_app/features/lodgings/providers/lodging_management_provider.dart';
import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AddLodgingScreen extends ConsumerStatefulWidget {
  const AddLodgingScreen({super.key, this.lodging});

  final Lodging? lodging;

  @override
  ConsumerState<AddLodgingScreen> createState() => _AddLodgingScreenState();
}

class _AddLodgingScreenState extends ConsumerState<AddLodgingScreen>
    with ListingWizardSteps {
  ListingOrganization? _organization;
  bool _saving = false, _saved = false;
  late final List<String> _initialDraft;
  late final Listenable _draftChanges;
  late final ListingPhotoDraft _photos;
  final _typeFieldKey = GlobalKey<FormFieldState<String>>();

  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  final _maxGuestsController = TextEditingController();
  final _totalRoomsController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();

  String _type = 'hotel';
  String _currency = 'UGX';
  String _checkInTime = '14:00';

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
    _checkInTime,
    _organization?.id ?? '',
    ..._photos.signature,
  ];

  LodgingListingDraft get _draft => LodgingListingDraft(
    type: _type,
    currency: _currency,
    title: _titleController.text,
    price: _priceController.text,
    description: _descriptionController.text,
    address: _addressController.text,
    city: _cityController.text,
    country: _countryController.text,
    latitude: _latitudeController.text,
    longitude: _longitudeController.text,
    maxGuests: _maxGuestsController.text,
    totalRooms: _totalRoomsController.text,
    checkInTime: _checkInTime,
  );

  @override
  bool get wizardBusy => _saving;

  @override
  void initState() {
    super.initState();
    final start = LodgingListingDraft.from(widget.lodging);
    _titleController.text = start.title;
    _priceController.text = start.price;
    _descriptionController.text = start.description;
    _addressController.text = start.address;
    _cityController.text = start.city;
    _countryController.text = start.country;
    _maxGuestsController.text = start.maxGuests;
    _totalRoomsController.text = start.totalRooms;
    _latitudeController.text = start.latitude;
    _longitudeController.text = start.longitude;
    _type = start.type;
    _currency = start.currency;
    _checkInTime = start.checkInTime;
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
    if (_saving || ref.read(lodgingManagementProvider).isLoading) return;
    final draft = _draft;
    final invalidStep = draft.invalidStep();
    if (invalidStep != null) {
      showInvalidStep(invalidStep);
      return;
    }
    setState(() => _saving = true);
    try {
      final data = draft.toPayload(
        amenities: widget.lodging?.amenities ?? [],
        organizationId: widget.lodging == null ? _organization?.id : null,
      );
      final notifier = ref.read(lodgingManagementProvider.notifier);
      final success = widget.lodging != null
          ? await notifier.updateLodging(
              widget.lodging!.id,
              data,
              photoDraft: _photos,
            )
          : await notifier.createLodging(data, photoDraft: _photos);

      if (!mounted) return;
      if (success) {
        _saved = true;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.success(
            content: Text(
              widget.lodging != null ? 'Lodging updated.' : 'Lodging added.',
            ),
          ),
        );
        Navigator.pop(context);
      } else {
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
      onPreviousStep: currentStep == 0 ? null : () => goToStep(currentStep - 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.lodging != null ? 'Edit Lodging' : 'Add Lodging'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(value: (currentStep + 1) / 5),
          ),
        ),
        body: AbsorbPointer(
          absorbing: isLoading,
          child: PageView(
            controller: pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < steps.length; i++)
                FieldScope(key: stepKeys[i], child: steps[i]),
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
                  onRetry: submitListing,
                  isSaving: isLoading,
                ),
                ListingWizardFooter(
                  step: currentStep,
                  steps: 5,
                  label: const [
                    'Lodging type',
                    'Location',
                    'Details',
                    'Photos',
                    'Title & price',
                  ][currentStep],
                  isEditing: widget.lodging != null,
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
          items: [
            for (final entry in LodgingListingDraft.types.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          validator: LodgingListingDraft.typeError,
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
          validator: LodgingListingDraft.requiredError,
        ),
        const SizedBox(height: 16),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _cityController,
          decoration: const InputDecoration(
            labelText: 'City',
            border: OutlineInputBorder(),
          ),
          validator: LodgingListingDraft.requiredError,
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
        ListingCoordinateFields(
          latitude: _latitudeController,
          longitude: _longitudeController,
          outlined: true,
          onEdited: () =>
              stepKeys[currentStep].currentState?.revalidateEdited(),
        ),
      ],
    );
  }

  Future<void> _pickCheckInTime() async {
    final [hour, minute] = _checkInTime.split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
      helpText: 'Check-in from',
    );
    if (picked == null || !mounted) return;
    String two(int value) => value.toString().padLeft(2, '0');
    setState(() => _checkInTime = '${two(picked.hour)}:${two(picked.minute)}');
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
                validator: LodgingListingDraft.countError,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _maxGuestsController,
                validator: LodgingListingDraft.countError,
                decoration: const InputDecoration(
                  labelText: 'Guests per room',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: Text('Check-in from $_checkInTime'),
          subtitle: const Text(
            'Local time. Refund deadlines and your payout are counted from it. Changes apply to bookings you confirm later.',
          ),
          trailing: const Icon(Icons.edit_outlined),
          onTap: _saving ? null : _pickCheckInTime,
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
          validator: LodgingListingDraft.requiredError,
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
      ListingPhotoEditor(draft: _photos, onAdd: () => pickPhotos(_photos)),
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
          validator: LodgingListingDraft.requiredError,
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
                validator: LodgingListingDraft.priceError,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
