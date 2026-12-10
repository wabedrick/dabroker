import 'dart:io';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';

import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/providers/lodging_management_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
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
  final _formKey = GlobalKey<FormState>();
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
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();

  // State
  String _type = 'hotel';
  String _currency = 'USD';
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
      if (['hostel', 'hostels', 'apartment', 'apartments',
          'furnished_apartment', 'furnished-apartment'].contains(l.type)) {
        _type = '';
      } else {
        _type = l.type == 'guesthouse' ? 'guest_house' : l.type ?? 'hotel';
      }
      _currency = l.currency ?? 'USD';
      if (l.media != null) {
        _existingImages.addAll(l.media!);
      }
    } else {
      _totalRoomsController.text = '1';
    }
  }

  Future<void> _pickImages() async {
    final List<XFile> images = await _picker.pickMultiImage(
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 82,
    );
    if (images.isNotEmpty) {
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
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Location services are disabled.'),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () => Geolocator.openLocationSettings(),
              ),
            ),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Location permissions are denied')),
            );
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Location permissions are permanently denied, we cannot request permissions.',
              ),
            ),
          );
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition();
      setState(() {
        _latitudeController.text = position.latitude.toString();
        _longitudeController.text = position.longitude.toString();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error getting location: $e')));
      }
    }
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

    if (result != null) {
      setState(() {
        _latitudeController.text = result.latitude.toString();
        _longitudeController.text = result.longitude.toString();
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final data = {
      'title': _titleController.text,
      'type': _type,
      'currency': _currency,
      'price_per_night': double.tryParse(_priceController.text),
      'max_guests': int.tryParse(_maxGuestsController.text),
      'total_rooms': int.tryParse(_totalRoomsController.text),
      'description': _descriptionController.text,
      'address': _addressController.text,
      'city': _cityController.text,
      'country': _countryController.text,
      if (widget.lodging == null && _organization != null) 'organization': _organization!.id,
      'latitude': double.tryParse(_latitudeController.text),
      'longitude': double.tryParse(_longitudeController.text),
      'amenities': [],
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save lodging: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lodgingManagementProvider);
    final isLoading = state.isLoading;
    final isEditing = widget.lodging != null;
    final colorScheme = Theme.of(context).colorScheme;

    final steps = [
      _buildStep1Type(),
      _buildStep2Location(),
      _buildStep3Details(),
      _buildStep4Photos(),
      _buildStep5NamePrice(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Lodging' : 'Add Lodging'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_currentStep + 1) / steps.length,
            backgroundColor: colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation(colorScheme.primary),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: steps,
              ),
            ),
            SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(top: BorderSide(color: colorScheme.outlineVariant.withAlpha(50))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_currentStep > 0)
                      TextButton(
                        onPressed: isLoading
                            ? null
                            : () {
                                setState(() => _currentStep--);
                                _pageController.previousPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              },
                        child: const Text('Back'),
                      )
                    else
                      const SizedBox(width: 64),
                    Row(
                      children: List.generate(
                        steps.length,
                        (index) => Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _currentStep == index
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest,
                          ),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: isLoading
                          ? null
                          : () {
                              if (_currentStep == 0 && !_typeFieldKey.currentState!.validate()) {
                                return;
                              }
                              if (_currentStep < steps.length - 1) {
                                // Basic validation for current step could go here
                                setState(() => _currentStep++);
                                _pageController.nextPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              } else {
                                if (_formKey.currentState!.validate()) {
                                  _submit();
                                }
                              }
                            },
                      child: isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(_currentStep < steps.length - 1 ? 'Next' : (isEditing ? 'Update' : 'Publish')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1Type() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('What kind of place will you host?', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        if (widget.lodging == null) ListingOwnerField(
          value: _organization, onChanged: (value) => setState(() => _organization = value),
        ),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
          key: _typeFieldKey,
          initialValue: _type.isEmpty ? null : _type,
          decoration: const InputDecoration(
            labelText: 'Property Type',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'hotel', child: Text('Hotel 🏨')),
            DropdownMenuItem(value: 'guest_house', child: Text('Guest House 🏠')),
            DropdownMenuItem(value: 'lodge', child: Text('Lodge 🏕️')),
            DropdownMenuItem(value: 'resort', child: Text('Resort 🌴')),
            DropdownMenuItem(value: 'villa', child: Text('Villa 🏡')),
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
        Text('Where is your place located?', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        TextFormField(
          controller: _countryController,
          decoration: const InputDecoration(labelText: 'Country', border: OutlineInputBorder()),
          validator: (v) => v?.isEmpty == true ? 'Required' : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _cityController,
          decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder()),
          validator: (v) => v?.isEmpty == true ? 'Required' : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _addressController,
          decoration: const InputDecoration(labelText: 'Street address', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 24),
        Text('Map Pin', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _latitudeController,
                decoration: const InputDecoration(labelText: 'Latitude', border: OutlineInputBorder()),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                controller: _longitudeController,
                decoration: const InputDecoration(labelText: 'Longitude', border: OutlineInputBorder()),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                label: const Text('Current Location'),
                onPressed: _getCurrentLocation,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.map),
                label: const Text('Pick on Map'),
                onPressed: _pickLocationOnMap,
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
        Text('Share some basics about your place', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _totalRoomsController,
                decoration: const InputDecoration(labelText: 'Total Rooms', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
                validator: (v) => v?.isEmpty == true ? 'Required' : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                controller: _maxGuestsController,
                decoration: const InputDecoration(labelText: 'Guests per room', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Describe your place', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextFormField(
          controller: _descriptionController,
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
        Text('Add some photos of your place', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text('You can add more or make changes later.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant)),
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
                      errorBuilder: (context, error, stackTrace) => Container(width: 100, height: 100, color: Colors.grey[300]),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: GestureDetector(
                      onTap: () => _removeExistingImage(index),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.close, color: Colors.white, size: 16),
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
                    child: Image.file(file, width: 100, height: 100, fit: BoxFit.cover),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: GestureDetector(
                      onTap: () => _removeImage(index),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.close, color: Colors.white, size: 16),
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
                  border: Border.all(color: colorScheme.outlineVariant, style: BorderStyle.solid),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 32, color: colorScheme.primary),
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
        Text('Now, let\'s give your place a title', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text('Short titles work best. Have fun with it—you can always change it later.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        TextFormField(
          controller: _titleController,
          decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
          maxLength: 50,
          validator: (v) => v?.isEmpty == true ? 'Required' : null,
        ),
        const SizedBox(height: 32),
        Text('Now, set your price', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              flex: 1,
              child: DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'Currency', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'USD', child: Text('USD')),
                  DropdownMenuItem(value: 'UGX', child: Text('UGX')),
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
                validator: (v) => v?.isEmpty == true ? 'Required' : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
