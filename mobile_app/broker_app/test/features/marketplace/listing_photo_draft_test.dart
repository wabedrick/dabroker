import 'dart:async';
import 'dart:io';
import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:flutter_test/flutter_test.dart';

class _Server {
  int creates = 0, updates = 0;
  final uploads = <String>[];
  final keys = <String>[];
  final photos = <String, PhotoReceipt>{};
  final operations = <String>[];
  String? failFile;
  bool loseUploadResponse = false, loseCreateResponse = false;
  Completer<void>? pending;
  Future<String> save(ListingPhotoDraft draft) => draft.save<String>(
    create: (key) async {
      creates++;
      keys.add(key);
      if (loseCreateResponse) {
        loseCreateResponse = false;
        throw 'Response lost';
      }
      return 'listing';
    },
    update: (id) async {
      updates++;
      return id;
    },
    idOf: (id) => id,
    upload: (id, file, token, progress) async {
      uploads.add(file.path);
      operations.add('upload:${file.path}');
      await pending?.future;
      if (file.path == failFile) throw 'Upload interrupted';
      progress(10, 10);
      final photo = photos.putIfAbsent(
        token,
        () => PhotoReceipt(token, 'https://example.test/$token.webp'),
      );
      if (loseUploadResponse) {
        loseUploadResponse = false;
        throw 'Response lost';
      }
      return photo;
    },
    delete: (id, photoId) async {
      operations.add('delete:$photoId');
      photos.remove(photoId);
    },
    order: (id, ids) async {
      operations.add('order:${ids.join(',')}');
    },
  );
}

void main() {
  test(
    'retry skips confirmed uploads and updates the acknowledged listing',
    () async {
      final draft = ListingPhotoDraft()
        ..addFiles([File('one'), File('two'), File('three')]);
      addTearDown(draft.dispose);
      final server = _Server()..failFile = 'two';
      await expectLater(server.save(draft), throwsA('Upload interrupted'));
      expect(draft.listingId, 'listing');
      server.failFile = null;
      await server.save(draft);
      expect(server.creates, 1);
      expect(server.updates, 1);
      expect(server.uploads, ['one', 'two', 'two', 'three']);
      expect(draft.items.every((p) => p.mediaId != null), isTrue);
      expect(draft.error, isNull);
    },
  );

  test(
    'lost create and upload responses reuse their stable request keys',
    () async {
      final draft = ListingPhotoDraft()..addFiles([File('one')]);
      addTearDown(draft.dispose);
      final server = _Server()..loseCreateResponse = true;
      await expectLater(server.save(draft), throwsA('Response lost'));
      server.loseUploadResponse = true;
      await expectLater(server.save(draft), throwsA('Response lost'));
      await server.save(draft);
      expect(server.keys, [draft.requestId, draft.requestId]);
      expect(server.photos, hasLength(1));
      expect(server.updates, 2);
    },
  );

  test(
    'replacement and cover ordering complete before deleting old photos',
    () async {
      final draft =
          ListingPhotoDraft(
              listingId: 'listing',
              existing: const [PhotoReceipt('old', 'old.jpg')],
            )
            ..supportOrdering(true)
            ..addFiles([File('new')]);
      addTearDown(draft.dispose);
      draft.remove(draft.items.first);
      final server = _Server()..failFile = 'new';
      await expectLater(server.save(draft), throwsA('Upload interrupted'));
      expect(server.operations.where((o) => o.startsWith('delete:')), isEmpty);
      server.failFile = null;
      await server.save(draft);
      expect(server.operations.last, 'delete:old');
      expect(
        server.operations[server.operations.length - 2],
        startsWith('order:'),
      );
    },
  );

  test('removing an uncertain upload resolves it before cleanup', () async {
    final draft = ListingPhotoDraft()..addFiles([File('uncertain')]);
    addTearDown(draft.dispose);
    final server = _Server()..loseUploadResponse = true;
    await expectLater(server.save(draft), throwsA('Response lost'));
    draft.remove(draft.items.first);
    await server.save(draft);
    expect(server.photos, isEmpty);
    expect(server.creates, 1);
    expect(draft.items, isEmpty);
  });

  test(
    'cover changes preserve photo identities and acknowledged files',
    () async {
      final draft = ListingPhotoDraft(
        existing: const [
          PhotoReceipt('a', 'a.jpg'),
          PhotoReceipt('b', 'b.jpg'),
        ],
        listingId: 'listing',
      )..supportOrdering(true);
      addTearDown(draft.dispose);
      final server = _Server();
      draft.move(1, 0);
      await server.save(draft);
      expect(server.operations, ['order:b,a']);
      expect(server.uploads, isEmpty);
      expect(draft.items.first.mediaId, 'b');
    },
  );

  test(
    'legacy servers do not receive ordering calls and duplicate picks are ignored',
    () async {
      final draft = ListingPhotoDraft(
        existing: const [PhotoReceipt('a', 'a.jpg')],
        listingId: 'listing',
      )..addFiles([File('new'), File('new')]);
      addTearDown(draft.dispose);
      expect(draft.canArrange, isFalse);
      expect(draft.items, hasLength(2));
      draft.move(1, 0);
      expect(draft.items.first.mediaId, 'a');
      await _Server().save(draft);
    },
  );

  test(
    'in-flight duplicate saves are rejected and disposal ignores late progress',
    () async {
      final draft = ListingPhotoDraft()..addFiles([File('one')]);
      final server = _Server()..pending = Completer<void>();
      final first = server.save(draft);
      await Future<void>.delayed(Duration.zero);
      await expectLater(server.save(draft), throwsStateError);
      draft.dispose();
      server.pending!.complete();
      await first;
      expect(server.creates, 1);
    },
  );
}
