import 'package:supabase_flutter/supabase_flutter.dart';

/// Application-level exception with a user-friendly message.
class AppException implements Exception {
  const AppException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// Maps low-level Supabase, validation, and runtime errors into safe messages.
String mapErrorMessage(Object error) {
  if (error is AppException) {
    return error.message;
  }
  if (error is AuthException) {
    return error.message.isNotEmpty
        ? error.message
        : 'Authentication failed. Please verify your credentials and try again.';
  }
  if (error is PostgrestException) {
    if (error.code == '42501') {
      return 'You do not have permission to access or modify this item.';
    }
    if (error.code == '23514') {
      return 'Submitted item values failed database validation constraints.';
    }
    if (error.code == 'PGRST116') {
      return 'The requested item could not be found.';
    }
    return error.message.isNotEmpty
        ? error.message
        : 'A database error occurred. Please try again.';
  }
  if (error is FormatException) {
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}
