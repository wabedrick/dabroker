import 'dart:async';

/// Platform-independent push capability; SDK details stay in its adapter.
abstract interface class PushMessagingClient {
  Future<bool> initialize();
  Stream<bool> get foregroundRefreshes;
  Stream<bool> get openedRefreshes;
  Stream<String> get tokenChanges;
  Future<bool> shouldRefreshInitially();
  Future<String?> token();
}

class NotificationService {
  NotificationService({
    required this.client,
    required this.onRefresh,
    required this.onToken,
    this.onUnavailable,
  });
  final PushMessagingClient client;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String) onToken;
  final void Function()? onUnavailable;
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
      ]);
      final refreshInitially = await client.shouldRefreshInitially();
      if (_disposed) return;
      if (refreshInitially) unawaited(_refresh());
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
    if (_disposed) return;
    try {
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
