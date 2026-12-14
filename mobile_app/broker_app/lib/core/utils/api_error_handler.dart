import 'dart:io';

import 'package:dio/dio.dart';

class ApiErrorHandler {
  static const fallback = 'Could not complete the request. Please try again.';
  static final _technical = RegExp(
    r'DioException|SQLSTATE|Stack trace|Traceback|#0\s|Instance of |SocketException|HandshakeException|type .+ is not a subtype|[A-Za-z]:\\|/var/www/|storage/app/private|<html|<!doctype|Bearer\s|(?:token|api[_-]?key|password)\s*=',
    caseSensitive: false,
  );
  static String _safe(String value) {
    final message = value.trim().replaceFirst(
      RegExp(r'^(?:Exception|FormatException):\s*'),
      '',
    );
    if (message.isEmpty ||
        _technical.hasMatch(message) ||
        message.startsWith('Bad state:') ||
        message.startsWith('{')) {
      return fallback;
    }
    return switch (message) {
      'Unauthenticated.' => 'Your session has expired. Please sign in again.',
      'Invalid credentials' ||
      'Invalid credentials.' ||
      'These credentials do not match our records.' =>
        'The sign-in details are incorrect. Check them and try again.',
      'The email has already been taken.' =>
        'This email is already registered. Sign in or reset your password.',
      _ => message,
    };
  }

  static String getErrorMessage(Object? error) {
    if (error == null) return fallback;
    if (error is String) {
      return _safe(error);
    }

    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      // Server diagnostics must never be rendered as customer feedback.
      if (statusCode != null && statusCode >= 500) {
        return _statusMessage(statusCode);
      }
      if (error.response != null && error.response?.data != null) {
        final data = error.response!.data;

        // Handle Laravel validation and JSON error responses
        if (data is Map) {
          if (data.containsKey('errors')) {
            final errors = data['errors'];
            if (errors is Map) {
              final messages = <String>[];
              errors.forEach((key, value) {
                if (value is List) {
                  messages.addAll(value.whereType<String>().map(_safe));
                } else if (value is String) {
                  messages.add(_safe(value));
                }
              });
              if (messages.isNotEmpty) {
                return messages.toSet().join('\n');
              }
            }
          }

          if (data['message'] is String) {
            final message = (data['message'] as String).trim();
            if (message.isNotEmpty) {
              return _safe(message);
            }
          }
        }
      }

      if (error.type == DioExceptionType.badResponse && statusCode != null) {
        return _statusMessage(statusCode);
      }

      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'Connection timed out. Please check your internet connection and try again.';
        case DioExceptionType.badResponse:
          return statusCode != null
              ? _statusMessage(statusCode)
              : 'Server error. Please try again.';
        case DioExceptionType.badCertificate:
          return 'Secure connection failed due to an invalid server certificate.';
        case DioExceptionType.cancel:
          return 'Request cancelled';
        case DioExceptionType.connectionError:
          return 'Unable to connect to the server. Please check your internet connection.';
        case DioExceptionType.unknown:
          final underlying = error.error;
          if (underlying is SocketException) {
            return 'Unable to connect to the server. Please check your internet connection.';
          }
          if (underlying is HandshakeException || underlying is TlsException) {
            return 'Secure connection failed. Please check your network and try again.';
          }
          return 'A network error occurred. Please try again.';
      }
    }
    if (error is SocketException) {
      return 'Unable to connect. Check your connection and try again.';
    }
    if (error is HandshakeException || error is TlsException) {
      return 'Could not establish a secure connection. Please try again.';
    }
    if (error is FormatException) return _safe(error.message);
    if (error is Error) return fallback;
    return _safe(error.toString());
  }

  static String _statusMessage(int statusCode) {
    return switch (statusCode) {
      401 => 'Your session has expired. Please sign in again.',
      403 => 'You do not have permission to perform this action.',
      404 => 'The requested resource was not found.',
      413 => 'The uploaded file is too large.',
      422 => 'Please check the submitted information and try again.',
      429 => 'Too many requests. Please wait a moment and try again.',
      >= 500 && <= 599 =>
        'The server is temporarily unavailable. Please try again shortly.',
      _ => 'Server error ($statusCode). Please try again.',
    };
  }
}
