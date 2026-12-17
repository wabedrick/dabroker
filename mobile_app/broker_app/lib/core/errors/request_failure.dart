import 'package:dio/dio.dart';

import '../utils/api_error_handler.dart';

/// A failed request, as repositories report it to the rest of the app.
///
/// [message] is already safe to show (server diagnostics are never included).
/// [statusCode] and [fieldErrors] let callers react to specific outcomes, such
/// as a 409 conflict or a validation error on one field, without inspecting
/// transport exceptions.
class RequestFailure implements Exception {
  const RequestFailure(
    this.message, {
    this.statusCode,
    this.fieldErrors = const {},
  });

  /// Wraps any error from a request. A [RequestFailure] is returned as is.
  factory RequestFailure.from(Object error) {
    if (error is RequestFailure) return error;
    final message = ApiErrorHandler.getErrorMessage(error);
    if (error is! DioException) return RequestFailure(message);
    final body = error.response?.data;
    final errors = body is Map ? body['errors'] : null;
    return RequestFailure(
      message,
      statusCode: error.response?.statusCode,
      fieldErrors: {
        if (errors is Map)
          for (final entry in errors.entries)
            '${entry.key}': _messages(entry.value),
      },
    );
  }

  /// A field's messages: Laravel sends a list, some endpoints one string.
  static List<String> _messages(Object? value) => switch (value) {
    final List<dynamic> list => [...list.whereType<String>()],
    final String text => [text],
    _ => const [],
  };

  final String message;
  final int? statusCode;

  /// Server validation messages by field name.
  final Map<String, List<String>> fieldErrors;

  @override
  String toString() => message;
}
