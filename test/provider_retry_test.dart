import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/core/network/provider_retry.dart';

void main() {
  group('retryOnlyLostConnections', () {
    const lost = ApiException(message: 'Could not reach the server.');
    const refused = ApiException(
      message: 'Not signed in.',
      statusCode: 403,
      code: ApiErrorCode.forbidden,
    );

    test('tries a lost connection again, quickly, three times', () {
      expect(retryOnlyLostConnections(0, lost), const Duration(seconds: 1));
      expect(retryOnlyLostConnections(1, lost), const Duration(seconds: 2));
      expect(retryOnlyLostConnections(2, lost), const Duration(seconds: 4));
      expect(retryOnlyLostConnections(3, lost), isNull);
    });

    test('shows at once what the server answered', () {
      expect(retryOnlyLostConnections(0, refused), isNull);
      expect(
        retryOnlyLostConnections(
          0,
          const ApiException(message: 'x', statusCode: 500),
        ),
        isNull,
      );
    });

    test('does not repeat other errors', () {
      expect(retryOnlyLostConnections(0, StateError('x')), isNull);
    });
  });
}
