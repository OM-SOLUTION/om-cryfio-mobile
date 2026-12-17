import 'package:om_cryfio/core/network/api_response.dart';

/// How long the app waits before loading a failed provider again, or null to
/// give up and show the error.
///
/// Riverpod's own default retries every failure up to 10 times with growing
/// delays (about 40 seconds in all), and the screen shows its loading spinner
/// the whole time. For this app that hides the real problem: a refused
/// request (not signed in, folder gone, server error) answers the same way
/// every time, and every list already has a "Try again" button. So only a
/// failed connection is tried again, a few times and quickly; anything the
/// server answered is shown at once.
Duration? retryOnlyLostConnections(int retryCount, Object error) {
  if (retryCount >= 3) return null;
  if (error is ApiException && error.isNetworkError) {
    // 1 s, 2 s, then 4 s.
    return Duration(seconds: 1 << retryCount);
  }
  return null;
}
