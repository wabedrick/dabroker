import 'dart:async';

/// What a tapped push opens, as sent by the server (`kind` and `id`).
typedef PushTarget = ({String kind, String id});

/// Reads the target from a push's data, or null if it has none.
PushTarget? pushTargetFrom(Map<String, Object?> data) {
  final kind = data['kind'], id = data['id'];
  if (kind is! String || id is! String) return null;
  if (kind.trim().isEmpty || id.trim().isEmpty) return null;
  return (kind: kind, id: id);
}

/// Platform-independent push capability; SDK details stay in its adapter.
abstract interface class PushMessagingClient {
  Future<bool> initialize();

  /// Asks the phone's owner once. Refusing leaves the in-app list working.
  Future<void> requestPermission();
  Stream<bool> get foregroundRefreshes;
  Stream<bool> get openedRefreshes;
  Stream<String> get tokenChanges;
  Future<bool> shouldRefreshInitially();
  Future<String?> token();

  /// Targets of pushes tapped while the app was running in the background.
  Stream<PushTarget> get openedTargets;

  /// The target of the push that launched the app, if any.
  Future<PushTarget?> initialTarget();
}

class NotificationService {
  NotificationService({
    required this.client,
    required this.onRefresh,
    required this.onToken,
    this.onOpen,
    this.onUnavailable,
    this.isSignedIn = _always,
  });

  static bool _always() => true;

  final PushMessagingClient client;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String) onToken;

  /// Opens the screen a tapped push refers to.
  final void Function(PushTarget target)? onOpen;
  final void Function()? onUnavailable;

  /// Guests get no notifications, so they are not asked to allow them.
  final bool Function() isSignedIn;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<void>? _initializing;
  bool _initialized = false;
  bool _disposed = false;

  Future<void> init() {
    if (_disposed || _initialized) return Future.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      if (!await client.initialize() || _disposed) return;
      void refresh(bool requested) {
        if (requested && !_disposed) unawaited(_refresh());
      }

      void streamError(Object _, StackTrace __) {
        if (!_disposed) onUnavailable?.call();
      }

      _subscriptions.addAll([
        client.foregroundRefreshes.listen(refresh, onError: streamError),
        client.openedRefreshes.listen(refresh, onError: streamError),
        client.tokenChanges.listen(
          (token) => unawaited(_sendToken(token)),
          onError: streamError,
        ),
        client.openedTargets.listen(_open, onError: streamError),
      ]);
      final refreshInitially = await client.shouldRefreshInitially();
      if (_disposed) return;
      if (refreshInitially) unawaited(_refresh());
      final launchedBy = await client.initialTarget();
      if (_disposed) return;
      if (launchedBy != null) _open(launchedBy);
      _initialized = true;
      await registerDeviceToken();
    } catch (_) {
      if (!_disposed) onUnavailable?.call();
      await _cancelListeners();
    } finally {
      _initializing = null;
    }
  }

  Future<void> registerDeviceToken() async {
    if (_disposed || !isSignedIn()) return;
    try {
      await client.requestPermission();
      final token = await client.token();
      if (token != null) await _sendToken(token);
    } catch (_) {
      if (!_disposed) onUnavailable?.call();
    }
  }

  Future<void> _sendToken(String token) async {
    if (_disposed) return;
    try {
      await onToken(token);
    } catch (_) {
      if (!_disposed) onUnavailable?.call();
    }
  }

  void _open(PushTarget target) {
    if (_disposed) return;
    try {
      onOpen?.call(target);
    } catch (_) {
      onUnavailable?.call();
    }
  }

  Future<void> _refresh() async {
    if (_disposed) return;
    try {
      await onRefresh();
    } catch (_) {
      if (!_disposed) onUnavailable?.call();
    }
  }

  Future<void> _cancelListeners() async {
    final listeners = List.of(_subscriptions);
    _subscriptions.clear();
    await Future.wait(listeners.map((subscription) => subscription.cancel()));
  }

  Future<void> dispose() async {
    _disposed = true;
    await _cancelListeners();
  }
}
