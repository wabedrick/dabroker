import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/room.dart';
import 'package:broker_app/features/properties/providers/property_rooms_provider.dart';
import 'package:broker_app/core/utils/money_format.dart';

class ManageRoomsScreen extends ConsumerStatefulWidget {
  final Property property;

  const ManageRoomsScreen({super.key, required this.property});

  @override
  ConsumerState<ManageRoomsScreen> createState() => _ManageRoomsScreenState();
}

class _ManageRoomsScreenState extends ConsumerState<ManageRoomsScreen> {
  PropertyRoomsController get _controller =>
      ref.read(propertyRoomsProvider(widget.property.id).notifier);

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(error))),
    );
  }

  Future<void> _deleteRoom(Room room) async {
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

  void _showRoomDialog({Room? room}) {
    showDialog(
      context: context,
      builder: (context) => _RoomDialog(
        property: widget.property,
        room: room,
        controller: _controller,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = propertyRoomsProvider(widget.property.id);
    ref.listen(provider.select((state) => state.error), (_, error) {
      if (error != null) _showError(error);
    });
    final state = ref.watch(provider);
    final rooms = state.rooms;
    return Scaffold(
      appBar: AppBar(title: Text('Manage Rooms - ${widget.property.title}')),
      body: state.loading
          ? const Center(child: CircularProgressIndicator())
          : rooms.isEmpty
          ? const Center(child: Text('No rooms added yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: rooms.length,
              itemBuilder: (context, index) {
                final room = rooms[index];
                return Card(
                  child: ListTile(
                    title: Text(room.name),
                    subtitle: Text(
                      '${formatMoney(room.price, room.currency)} ${room.isAvailable ? "(Available)" : "(Occupied)"}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit room',
                          icon: const Icon(Icons.edit),
                          onPressed: () => _showRoomDialog(room: room),
                        ),
                        IconButton(
                          tooltip: 'Delete room',
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteRoom(room),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showRoomDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _RoomDialog extends StatefulWidget {
  final Property property;
  final Room? room;
  final PropertyRoomsController controller;

  const _RoomDialog({
    required this.property,
    this.room,
    required this.controller,
  });

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _featuresController;
  late bool _isAvailable;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.room?.name);
    _priceController = TextEditingController(
      text: widget.room?.price.toString(),
    );
    _descriptionController = TextEditingController(
      text: widget.room?.description,
    );
    _featuresController = TextEditingController(
      text: widget.room?.features.join(', ') ?? '',
    );
    _isAvailable = widget.room?.isAvailable ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _featuresController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      await widget.controller.save(
        widget.room,
        PropertyRoomsController.payload(
          name: _nameController.text,
          price: double.parse(_priceController.text),
          currency: widget.property.currency,
          description: _descriptionController.text,
          features: _featuresController.text,
          available: _isAvailable,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.room == null ? 'Add Room' : 'Edit Room'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Room Name *'),
                validator: (v) => v?.isEmpty == true ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _priceController,
                decoration: InputDecoration(
                  labelText: 'Price (${widget.property.currency}) *',
                ),
                keyboardType: TextInputType.number,
                validator: (v) {
                  if (v?.isEmpty == true) return 'Required';
                  if (double.tryParse(v!) == null) return 'Invalid number';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _featuresController,
                decoration: const InputDecoration(
                  labelText: 'Features (comma separated)',
                  helperText: 'e.g. WiFi, Air Conditioning, Balcony',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(labelText: 'Description'),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                title: const Text('Available'),
                value: _isAvailable,
                onChanged: (v) => setState(() => _isAvailable = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
