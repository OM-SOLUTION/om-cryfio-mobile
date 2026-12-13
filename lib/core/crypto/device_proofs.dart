import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'package:om_cryfio/core/crypto/device_key.dart';

final class DeviceProofs {
  DeviceProofs({DateTime Function()? clock, Random? random})
    : _clock = clock ?? DateTime.now,
      _random = random ?? Random.secure();

  static const loginType = 'omcryfio-device-login+jwt';
  static const refreshType = 'omcryfio-device-refresh+jwt';

  final DateTime Function() _clock;
  final Random _random;

  /// Sent with `POST /auth/srp/finish`. [clientProof] must be the exact `clientProof` string.
  String loginProof({
    required DeviceKey deviceKey,
    required String challengeId,
    required String clientProof,
  }) {
    return _sign(deviceKey, loginType, {
      'challenge_id': challengeId,
      'srp_proof_hash': proofHash(clientProof),
    });
  }

  String refreshProof({
    required DeviceKey deviceKey,
    required String refreshUrl,
    required String refreshToken,
  }) {
    return _sign(deviceKey, refreshType, {
      'htm': 'POST',
      'htu': refreshUrl,
      'refresh_token_hash': proofHash(refreshToken),
    });
  }

  static String proofHash(String value) {
    final digest = SHA256Digest().process(
      Uint8List.fromList(ascii.encode(value)),
    );
    return base64UrlNoPad(digest);
  }

  String _sign(DeviceKey key, String type, Map<String, Object> claims) {
    final header = {'alg': 'ES256', 'typ': type};
    final payload = {
      'iat': _clock().millisecondsSinceEpoch ~/ 1000,
      'jti': _newJti(),
      ...claims,
    };
    final signingInput = '${_encodeJson(header)}.${_encodeJson(payload)}';
    final signature = key.sign(ascii.encode(signingInput));
    return '$signingInput.${base64UrlNoPad(signature)}';
  }

  String _newJti() =>
      base64UrlNoPad(List<int>.generate(32, (_) => _random.nextInt(256)));

  static String _encodeJson(Map<String, Object> value) =>
      base64UrlNoPad(utf8.encode(jsonEncode(value)));
}
