import 'dart:async';

import 'package:broker_app/core/notifications/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements PushMessagingClient {
  final foreground = StreamController<bool>.broadcast(sync: true);
  final opened = StreamController<bool>.broadcast(sync: true);
  final tokens = StreamController<String>.broadcast(sync: true);
  final openedTargetsController = StreamController<PushTarget>.broadcast(
    sync: true,
  );
  PushTarget? launchTarget;
  Future<bool> ready = Future.value(true);
  Future<String?> currentToken = Future.value('initial-test-token');
  bool initialRefresh = false;
  int initializes = 0;
  int tokenReads = 0;
  int permissionRequests = 0;
  @override
  Future<bool> initialize() {
    initializes++;
    return ready;
  }

  @override
  Future<void> requestPermission() async => permissionRequests++;

  @override
  Stream<bool> get foregroundRefreshes => foreground.stream;
  @override
  Stream<bool> get openedRefreshes => opened.stream;
  @override
  Stream<String> get tokenChanges => tokens.stream;
  @override
  Future<bool> shouldRefreshInitially() async => initialRefresh;
  @override
  Stream<PushTarget> get openedTargets => openedTargetsController.stream;
  @override
  Future<PushTarget?> initialTarget() async => launchTarget;
  @override
  Future<String?> token() {
    tokenReads++;
    return currentToken;
  }

  Future<void> close() async {
    await Future.wait([
      foreground.close(),
      opened.close(),
      tokens.close(),
      openedTargetsController.close(),
    ]);
  }
}

void main() {
  late _Client client;
  late NotificationService service;
  late List<String> tokens;
  late List<PushTarget> opens;
  int refreshes = 0, unavailable = 0;
  bool signedIn = true;
  setUp(() {
    client = _Client();
    tokens = [];
    opens = [];
    refreshes = 0;
    unavailable = 0;
    signedIn = true;
    service = NotificationService(
      client: client,
      onRefresh: () async {
        refreshes++;
      },
      onToken: (token) async {
        tokens.add(token);
      },
      onOpen: opens.add,
      onUnavailable: () {
        unavailable++;
      },
      isSignedIn: () => signedIn,
    );
    addTearDown(() async {
      await service.dispose();
      await client.close();
    });
  });
  test('asks to send notifications only after sign-in', () async {
    signedIn = false;
    await service.init();
    expect(client.permissionRequests, 0);
    expect(tokens, isEmpty);

    signedIn = true;
    await service.registerDeviceToken();
    expect(client.permissionRequests, 1);
    expect(tokens, ['initial-test-token']);
  });
  test(
    'stream errors stay contained without removing healthy listeners',
    () async {
      await service.init();
      client.foreground.addError(StateError('Platform stream unavailable'));
      client.foreground.add(true);
      expect(unavailable, 1);
      expect(refreshes, 1);
    },
  );
  test('concurrent initialization creates one set of listeners', () async {
    await Future.wait([service.init(), service.init(), service.init()]);
    await service.init();
    expect(client.initializes, 1);
    expect(client.tokenReads, 1);
    expect(tokens, ['initial-test-token']);
    client.foreground.add(true);
    expect(refreshes, 1);
  });
  test(
    'initial, foreground and opened messages honor refresh opt-out',
    () async {
      client.initialRefresh = true;
      await service.init();
      client.foreground.add(false);
      client.opened.add(false);
      expect(refreshes, 1);
      client.foreground.add(true);
      client.opened.add(true);
      expect(refreshes, 3);
      client.tokens.add('refreshed-test-token');
      expect(tokens, ['initial-test-token', 'refreshed-test-token']);
    },
  );
  test(
    'dispose cancels every subscription and prevents later callbacks',
    () async {
      await service.init();
      await service.dispose();
      expect(client.foreground.hasListener, isFalse);
      expect(client.opened.hasListener, isFalse);
      expect(client.tokens.hasListener, isFalse);
      client.foreground.add(true);
      client.tokens.add('late-test-token');
      await service.init();
      expect(refreshes, 0);
      expect(client.initializes, 1);
      expect(tokens, ['initial-test-token']);
    },
  );
  test(
    'dispose during platform initialization installs no listeners',
    () async {
      final ready = Completer<bool>();
      client.ready = ready.future;
      final pending = service.init();
      await service.dispose();
      ready.complete(true);
      await pending;
      expect(client.foreground.hasListener, isFalse);
      expect(client.tokenReads, 0);
    },
  );
  test('a token arriving after disposal is never submitted', () async {
    final token = Completer<String?>();
    client.currentToken = token.future;
    final pending = service.init();
    await Future<void>.delayed(Duration.zero);
    await service.dispose();
    token.complete('late-test-token');
    await pending;
    expect(tokens, isEmpty);
  });
  test('platform failures are contained and setup can be retried', () async {
    final ready = Completer<bool>();
    client.ready = ready.future;
    final pending = service.init();
    ready.completeError(StateError('Unavailable'));
    await pending;
    expect(unavailable, 1);
    client.ready = Future.value(true);
    await service.init();
    expect(client.initializes, 2);
    expect(client.foreground.hasListener, isTrue);
  });

  test('a push that launched the app opens its target once', () async {
    client.launchTarget = (kind: 'booking', id: 'b-1');
    await service.init();
    await service.init();
    expect(opens, [(kind: 'booking', id: 'b-1')]);
  });

  test('pushes tapped while running open their targets', () async {
    await service.init();
    client.openedTargetsController.add((kind: 'property_review', id: 'p-1'));
    expect(opens, [(kind: 'property_review', id: 'p-1')]);
    await service.dispose();
    client.openedTargetsController.add((kind: 'booking', id: 'b-2'));
    expect(opens, hasLength(1));
  });

  test('push data without a full target opens nothing', () {
    expect(pushTargetFrom({'kind': 'booking', 'id': 'b-1'}), (
      kind: 'booking',
      id: 'b-1',
    ));
    expect(pushTargetFrom({'kind': 'booking'}), isNull);
    expect(pushTargetFrom({'kind': ' ', 'id': 'x'}), isNull);
    expect(pushTargetFrom({'kind': 1, 'id': 'x'}), isNull);
  });
}
