import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';

/// Whether signing in failed because nothing answered at the server's address.
bool isServerUnreachable(Object error) =>
    error is AuthApiException && error.statusCode == null;

/// Text for the login screen when signing in failed.
///
/// It never shows backend or exception text: those can name internals, and the
/// "wrong email" and "wrong password" cases must look the same.
String loginErrorMessage(Object error) {
  if (error is AuthApiException) {
    final status = error.statusCode;
    if (status == null) {
      return 'Could not reach the server. Check your connection and try '
          'again.';
    }
    if (status == 429) {
      return 'Too many attempts. Wait a moment and try again.';
    }
    // The backend sends this only after the password has been proven, so it
    // tells a stranger nothing about the account.
    if (error.code == ApiErrorCode.accountSuspended) {
      return 'Your account is suspended. Contact support.';
    }
    if (status == 400 || status == 401 || status == 403 || status == 404) {
      return 'The email or password is not correct.';
    }
    return 'The server had a problem. Try again later.';
  }
  if (error is LoginFlowException) {
    return 'Could not sign in securely with this server.';
  }
  return 'Sign-in failed. Try again.';
}
