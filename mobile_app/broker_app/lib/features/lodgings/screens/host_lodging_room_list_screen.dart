import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/lodgings/providers/lodging_management_provider.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/providers/room_list_controller.dart';
import 'package:broker_app/features/lodgings/providers/lodging_rooms_provider.dart';

class HostLodgingRoomListScreen extends ConsumerStatefulWidget {
  final Lodging lodging;

  const HostLodgingRoomListScreen({super.key, required this.lodging});

  @override
  ConsumerState<HostLodgingRoomListScreen> createState() =>
      _HostLodgingRoomListScreenState();
}

class _HostLodgingRoomListScreenState
    extends ConsumerState<HostLodgingRoomListScreen> {
  RoomListController<LodgingRoom> get _controller =>
      ref.read(lodgingRoomsProvider(widget.lodging.id).notifier);

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(error))),
    );
  }

  Future<void> _deleteRoom(LodgingRoom room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Room'),
        content: Text('Are you sure you want to delete ${room.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await _controller.remove(room);
    } catch (error) {
      _showError(error);
    }
  }

  void _showRoomDialog({LodgingRoom? room}) {
    showDialog(
      context: context,
      builder: (context) => _RoomDialog(
        lodging: widget.lodging,
        room: room,
        onSaved: _controller.load,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = lodgingRoomsProvider(widget.lodging.id);
    ref.listen(provider.select((state) => state.error), (_, error) {
      if (error != null) _showError(error);
    });
    final roomState = ref.watch(provider);
    final rooms = roomState.rooms;
    return Scaffold(
      appBar: AppBar(
        title: Text('Rooms - ${widget.lodging.title}'),
        actions: [
          IconButton(
            tooltip: 'Add room',
            icon: const Icon(Icons.add),
            onPressed: () => _showRoomDialog(),
          ),
        ],
      ),
      body: roomState.loading
          ? const Center(child: CircularProgressIndicator())
          : rooms.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.meeting_room, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  const Text('No rooms added yet'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => _showRoomDialog(),
                    child: const Text('Add First Room'),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: rooms.length,
              itemBuilder: (context, index) {
                final room = rooms[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (room.media != null && room.media!.isNotEmpty)
                        _RoomThumbnail(
                          url:
                              room.media!.first.previewUrl ??
                              room.media!.first.url,
                        ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    room.name,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit room',
                                      icon: const Icon(
                                        Icons.edit,
                                        color: Colors.blue,
                                      ),
                                      onPressed: () =>
                                          _showRoomDialog(room: room),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete room',
                                      icon: const Icon(
                                        Icons.delete,
                                        color: Colors.red,
                                      ),
                                      onPressed: () => _deleteRoom(room),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Price: ${formatMoney(room.price, room.currency)} / night',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (room.capacity != null) ...[
                                  const Icon(
                                    Icons.person,
                                    size: 16,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Sleeps ${room.capacity}',
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                  const SizedBox(width: 16),
                                ],
                                if (room.quantity != null) ...[
                                  const Icon(
                                    Icons.hotel,
                                    size: 16,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${room.quantity} total rooms',
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                ],
                              ],
                            ),
                            if (room.description != null &&
                                room.description!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                room.description!,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _RoomThumbnail extends StatelessWidget {
  const _RoomThumbnail({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final pixels =
          constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
      final decodeWidth = ((pixels / 128).ceil() * 128).clamp(128, 1600);
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        child: Image.network(
          ImageHelper.fixUrl(url),
          width: double.infinity,
          height: 150,
          fit: BoxFit.cover,
          cacheWidth: decodeWidth,
          frameBuilder: photoFrameBuilder,
          errorBuilder: (context, error, stack) => const SizedBox(
            height: 150,
            child: PhotoUnavailable(label: 'Photo unavailable'),
          ),
        ),
      );
    },
  );
}

class _RoomDialog extends ConsumerStatefulWidget {
  final Lodging lodging;
  final LodgingRoom? room;
  final VoidCallback onSaved;

  const _RoomDialog({required this.lodging, this.room, required this.onSaved});

  @override
  ConsumerState<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends ConsumerState<_RoomDialog> {
  final _formKey = GlobalKey<FieldScopeState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _capacityController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();

  bool _isLoading = false;
  File? _selectedImage;
  final _picker = ImagePicker();

  String get _currency {
    final roomCurrency = widget.room?.currency?.trim();
    if (roomCurrency != null && roomCurrency.isNotEmpty) return roomCurrency;
    final lodgingCurrency = widget.lodging.currency?.trim();
    return lodgingCurrency == null || lodgingCurrency.isEmpty
        ? 'UGX'
        : lodgingCurrency;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _capacityController.dispose();
    _quantityController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.room != null) {
      _nameController.text = widget.room!.name;
      _priceController.text = widget.room!.price?.toString() ?? '';
      _capacityController.text = widget.room!.capacity?.toString() ?? '';
      _quantityController.text = widget.room!.quantity?.toString() ?? '';
      _descriptionController.text = widget.room!.description ?? '';
    }
  }

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 82,
    );
    if (image != null && mounted) {
      setState(() {
        _selectedImage = File(image.path);
      });
    }
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final data = {
      'name': _nameController.text,
      'price': double.tryParse(_priceController.text),
      'currency': _currency,
      'capacity': int.tryParse(_capacityController.text),
      'quantity': int.tryParse(_quantityController.text),
      'description': _descriptionController.text,
    };

    try {
      final notifier = ref.read(lodgingManagementProvider.notifier);
      final images = _selectedImage != null ? [_selectedImage!] : <File>[];

      bool success;
      if (widget.room == null) {
        success = await notifier.createLodgingRoom(
          widget.lodging.id,
          data,
          images: images,
        );
      } else {
        success = await notifier.updateLodgingRoom(
          widget.lodging.id,
          widget.room!.id,
          data,
          newImages: images,
        );
      }

      if (success && mounted) {
        Navigator.pop(context);
        widget.onSaved();
      } else if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: const Text(
              "Could not save the room. Your changes are still here.",
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        child: FieldScope(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.room == null ? 'Add Room' : 'Edit Room',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Image Picker
                GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    height: 150,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(12),
                      image: _selectedImage != null
                          ? DecorationImage(
                              image: ResizeImage(
                                FileImage(_selectedImage!),
                                width: 1080,
                              ),
                              fit: BoxFit.cover,
                            )
                          : widget.room?.media != null &&
                                widget.room!.media!.isNotEmpty
                          ? DecorationImage(
                              image: ResizeImage(
                                NetworkImage(
                                  ImageHelper.fixUrl(
                                    widget.room!.media!.first.url,
                                  ),
                                ),
                                width: 1080,
                              ),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child:
                        _selectedImage == null &&
                            (widget.room?.media == null ||
                                widget.room!.media!.isEmpty)
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_photo_alternate,
                                size: 48,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Add Photo',
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                            ],
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 24),

                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Room Name',
                    hintText: 'e.g. Deluxe Double Room',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Name is required' : null,
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceController,
                        decoration: InputDecoration(
                          labelText: 'Price per night',
                          prefixText: '$_currency ',
                          border: const OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (value) =>
                            value?.isEmpty ?? true ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextFormField(
                        controller: _quantityController,
                        decoration: const InputDecoration(
                          labelText: 'Quantity',
                          hintText: 'Number of these rooms',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _capacityController,
                  decoration: const InputDecoration(
                    labelText: 'Capacity (Guests)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    child: _isLoading
                        ? const CircularProgressIndicator()
                        : Text(
                            widget.room == null ? 'Add Room' : 'Save Changes',
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
