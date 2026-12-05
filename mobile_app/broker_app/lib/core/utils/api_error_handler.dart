import 'dart:io';

import 'package:dio/dio.dart';

class ApiErrorHandler {
  static String getErrorMessage(Object error) {
    if (error is String) {
      return error;
    }

    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (error.response != null && error.response?.data != null) {
        final data = error.response!.data;

        // Handle Laravel validation and JSON error responses
        if (data is Map<String, dynamic>) {
          if (data.containsKey('errors')) {
            final errors = data['errors'];
            if (errors is Map<String, dynamic>) {
              final messages = <String>[];
              errors.forEach((key, value) {
                if (value is List) {
                  messages.addAll(value.map((e) => e.toString()));
                } else if (value != null) {
                  messages.add(value.toString());
                }
              });
              if (messages.isNotEmpty) {
                return messages.join('\n');
              }
            }
          }

          if (data.containsKey('message') && data['message'] != null) {
            final message = data['message'].toString().trim();
            if (message.isNotEmpty) {
              return message;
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
    return error.toString();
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
