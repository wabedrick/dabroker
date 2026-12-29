/// Asks the person to agree to the current terms when the server refuses a
/// request until they do. Requests refused together share one question.
class PolicyPrompt {
  /// Shows the question; set by the widget that can open dialogs.
  Future<bool> Function()? handler;

  Future<bool>? _open;

  /// True once the terms are accepted. False when declined, or when nothing
  /// can ask.
  Future<bool> request() {
    final ask = handler;
    if (ask == null) return Future.value(false);
    return _open ??= ask().whenComplete(() => _open = null);
  }
}
