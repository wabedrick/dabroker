import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

class PhotoReceipt {
  const PhotoReceipt(this.id, this.url, {this.thumbnail});
  final String id, url;
  final String? thumbnail;
}

class DraftPhoto {
  DraftPhoto.local(this.file) : key = const Uuid().v4();
  DraftPhoto.remote(PhotoReceipt photo)
    : key = photo.id.isEmpty ? const Uuid().v4() : photo.id,
      mediaId = photo.id.isEmpty ? null : photo.id,
      url = photo.url,
      thumbnail = photo.thumbnail,
      file = null;
  final String key;
  final File? file;
  String? mediaId, url, thumbnail, error;
  bool attempted = false;
  final progress = ValueNotifier<double>(0);
}

/// One open form owns one session; acknowledged work survives its Retry button.
class ListingPhotoDraft extends ChangeNotifier {
  ListingPhotoDraft({this.listingId, List<PhotoReceipt> existing = const []}) {
    for (final photo in existing) {
      final entry = DraftPhoto.remote(photo);
      items.add(entry);
      _all.add(entry);
      if (photo.id.isNotEmpty) _serverOrder.add(photo.id);
    }
  }
  final requestId = const Uuid().v4();
  final edits = ValueNotifier<int>(0);
  final List<DraftPhoto> items = [], _retired = [], _all = [];
  final List<String> _serverOrder = [];
  final Set<String> _removed = {};
  String? listingId, error;
  String status = '';
  bool orderingSupported = false, busy = false, _disposed = false;
  int _createAttempts = 0;
  bool get canArrange =>
      !items.any((p) => p.file == null && p.mediaId == null) &&
      (orderingSupported || _serverOrder.isEmpty);
  List<String> get signature => [
    for (final p in items) p.key,
    ..._removed.map((id) => 'removed:$id'),
  ];

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _edit() {
    edits.value++;
    _notify();
  }

  void supportOrdering(bool value) {
    orderingSupported = value;
    _notify();
  }

  void addFiles(List<File> files) {
    if (busy) return;
    for (final file in files) {
      if (items.any((p) => p.file?.path == file.path)) continue;
      final entry = DraftPhoto.local(file);
      items.add(entry);
      _all.add(entry);
    }
    _edit();
  }

  void remove(DraftPhoto photo) {
    if (busy) return;
    if (photo.file == null && photo.mediaId == null) return;
    items.remove(photo);
    if (photo.mediaId != null) {
      _removed.add(photo.mediaId!);
    } else if (photo.attempted) {
      _retired.add(photo);
    }
    _edit();
  }

  void move(int from, int to) {
    if (busy || !canArrange || to < 0 || to >= items.length) return;
    items.insert(to, items.removeAt(from));
    _edit();
  }

  Future<T> save<T>({
    required Future<T> Function(String key) create,
    required Future<T> Function(String id) update,
    required String Function(T) idOf,
    required Future<PhotoReceipt> Function(
      String id,
      File file,
      String token,
      void Function(int, int) progress,
    )
    upload,
    required Future<void> Function(String id, String photoId) delete,
    required Future<void> Function(String id, List<String> ids) order,
  }) async {
    if (busy) throw StateError('A photo save is already running.');
    busy = true;
    error = null;
    status = 'Saving listing…';
    _notify();
    try {
      late T listing;
      if (listingId == null) {
        _createAttempts++;
        listing = await create(requestId);
        listingId = idOf(listing);
        // A previous POST may have reached the server without its response.
        if (_createAttempts > 1) listing = await update(listingId!);
      } else {
        listing = await update(listingId!);
      }

      final pending = [
        ...items,
        ..._retired,
      ].where((p) => p.file != null && p.mediaId == null).toList();
      for (var index = 0; index < pending.length; index++) {
        final photo = pending[index];
        photo.attempted = true;
        photo.error = null;
        status = 'Uploading photo ${index + 1} of ${pending.length}…';
        _notify();
        try {
          final receipt = await upload(listingId!, photo.file!, photo.key, (
            sent,
            total,
          ) {
            if (_disposed || total <= 0) return;
            final next = ((sent / total).clamp(0, 1) * 95).floor() / 100;
            if (photo.progress.value != next) photo.progress.value = next;
          });
          photo.mediaId = receipt.id;
          photo.url = receipt.url;
          photo.thumbnail = receipt.thumbnail;
          if (!_serverOrder.contains(receipt.id)) _serverOrder.add(receipt.id);
          if (_retired.contains(photo)) _removed.add(receipt.id);
          if (!_disposed) photo.progress.value = 1;
        } catch (error) {
          photo.error = error.toString();
          rethrow;
        }
        _notify();
      }
      final desired = [
        for (final p in items)
          if (p.mediaId != null) p.mediaId!,
        ..._serverOrder.where(_removed.contains),
      ];
      if (orderingSupported &&
          items.every((p) => p.mediaId != null) &&
          !listEquals(desired, _serverOrder)) {
        status = 'Saving photo order…';
        _notify();
        await order(listingId!, desired);
        _serverOrder
          ..clear()
          ..addAll(desired);
      }
      // Replacements and cover changes finish before any existing file is removed.
      for (final id in _removed.toList()) {
        status = 'Removing photo…';
        _notify();
        await delete(listingId!, id);
        _removed.remove(id);
        _serverOrder.remove(id);
      }
      _retired.clear();
      status = 'Photos saved';
      return listing;
    } catch (failure) {
      error = failure.toString();
      status = 'Your save needs attention';
      rethrow;
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    edits.dispose();
    for (final photo in _all) {
      photo.progress.dispose();
    }
    super.dispose();
  }
}
