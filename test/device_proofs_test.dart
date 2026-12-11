import 'dart:convert';

import 'package:om_cryfio/core/crypto/device_key.dart';
import 'package:om_cryfio/core/crypto/device_proofs.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _decodePart(String part) =>
    jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(part))))
    as Map<String, dynamic>;

void main() {
  final fixedTime = DateTime.utc(2026, 12, 11, 10);

  test('a device key survives a save and reload', () {
    final key = DeviceKey.generate();
    final restored = DeviceKey.fromPrivateKeyBytes(key.privateKeyBytes);

    expect(restored.publicJwk, key.publicJwk);
    final signature = restored.sign([1, 2, 3]);
    expect(signature, hasLength(64));
    expect(key.verify([1, 2, 3], signature), isTrue);
    expect(key.verify([1, 2, 4], signature), isFalse);
  });

  test('the public JWK is P-256 and has no private part', () {
    final jwk =
    jsonDecode(DeviceKey.generate().publicJwk) as Map<String, dynamic>;

    expect(jwk['kty'], 'EC');
    expect(jwk['crv'], 'P-256');
    expect(jwk.containsKey('d'), isFalse);
    expect(base64Url.decode(base64Url.normalize(jwk['x'] as String)),
        hasLength(32));
    expect(base64Url.decode(base64Url.normalize(jwk['y'] as String)),
        hasLength(32));
  });

  test('the login proof matches guide section 4.4', () {
    final key = DeviceKey.generate();
    final proof = DeviceProofs(clock: () => fixedTime).loginProof(
      deviceKey: key,
      challengeId: 'challenge-1',
      clientProof: 'client-proof-text',
    );

    final parts = proof.split('.');
    expect(parts, hasLength(3));
    expect(parts.every((p) => !p.contains('=')), isTrue);

    final header = _decodePart(parts[0]);
    expect(header, {'alg': 'ES256', 'typ': 'omcryfio-device-login+jwt'});

    final claims = _decodePart(parts[1]);
    expect(claims['iat'], fixedTime.millisecondsSinceEpoch ~/ 1000);
    expect(claims['jti'], matches(RegExp(r'^[A-Za-z0-9_-]{22,128}$')));
    expect(claims['challenge_id'], 'challenge-1');
    expect(claims['srp_proof_hash'],
        DeviceProofs.proofHash('client-proof-text'));

    final signature = base64Url.decode(base64Url.normalize(parts[2]));
    expect(key.verify(ascii.encode('${parts[0]}.${parts[1]}'), signature),
        isTrue);
  });

  test('the refresh proof matches guide section 4.4', () {
    final key = DeviceKey.generate();
    final proofs = DeviceProofs(clock: () => fixedTime);
    String refresh() => proofs.refreshProof(
      deviceKey: key,
      refreshUrl: 'http://localhost:8080/api/v1/auth/refresh',
      refreshToken: 'refresh-token',
    );
    final proof = refresh();

    final parts = proof.split('.');
    expect(_decodePart(parts[0])['typ'], 'omcryfio-device-refresh+jwt');
    final claims = _decodePart(parts[1]);
    expect(claims['htm'], 'POST');
    expect(claims['htu'], 'http://localhost:8080/api/v1/auth/refresh');
    expect(claims['refresh_token_hash'],
        DeviceProofs.proofHash('refresh-token'));

    // Every proof gets a new jti.
    expect(_decodePart(refresh().split('.')[1])['jti'],
        isNot(claims['jti']));
  });

  test('proofHash is base64url SHA-256 without padding', () {
    // SHA-256("abc") from FIPS 180-2.
    expect(DeviceProofs.proofHash('abc'),
        'ungWv48Bz-pBQUDeXa4iI7ADYaOWF3qctBD_YfIAFa0');
  });
}