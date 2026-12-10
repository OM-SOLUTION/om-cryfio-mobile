import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';

/// The backend's text when it sent one, since it is meant for people (for
/// example "Email already registered"). Network and parsing failures get fixed
/// wording instead, because their text names internals.
String registrationErrorMessage(Object error) {
  if (error is RegistrationApiException) {
    final message = error.message;
    // `RegistrationApi` writes these two texts itself when the backend did not
    // answer with a message of its own.
    if (message.startsWith('Could not reach backend')) {
      return 'Could not reach the server. Check your connection and try '
          'again.';
    }
    if (message.startsWith('Backend returned') ||
        message.startsWith('Backend response')) {
      return 'The server sent an unexpected answer. Try again later.';
    }
    if (message.trim().isNotEmpty) {
      return message;
    }
  }
  return 'Something went wrong. Try again.';
}
