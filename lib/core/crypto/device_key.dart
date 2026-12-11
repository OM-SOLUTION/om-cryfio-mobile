import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// private half never leaves the phone. It signs the login and refresh proofs.
final class DeviceKey {
  DeviceKey._(this._privateKey, this._publicKey);

  factory DeviceKey.generate() {
    final generator = ECKeyGenerator()
      ..init(
        ParametersWithRandom(ECKeyGeneratorParameters(_curve), _secureRandom()),
      );
    final pair = generator.generateKeyPair();
    return DeviceKey._(pair.privateKey, pair.publicKey);
  }

  factory DeviceKey.fromPrivateKeyBytes(List<int> privateKeyBytes) {
    if (privateKeyBytes.length != 32) {
      throw ArgumentError.value(
        privateKeyBytes.length,
        'privateKeyBytes',
        'A P-256 private key is 32 bytes.',
      );
    }
    final d = _bytesToBigInt(privateKeyBytes);
    if (d == BigInt.zero || d >= _curve.n) {
      throw ArgumentError('Invalid P-256 private key.');
    }
    final q = (_curve.G * d)!;
    return DeviceKey._(ECPrivateKey(d, _curve), ECPublicKey(q, _curve));
  }

  static final ECDomainParameters _curve = ECCurve_secp256r1();

  final ECPrivateKey _privateKey;
  final ECPublicKey _publicKey;

  /// The private scalar as 32 bytes, for secure storage only. Never log it.
  Uint8List get privateKeyBytes => _bigIntToBytes(_privateKey.d!, 32);

  String get publicJwk {
    final q = _publicKey.Q!;
    return jsonEncode({
      'kty': 'EC',
      'crv': 'P-256',
      'x': base64UrlNoPad(_bigIntToBytes(q.x!.toBigInteger()!, 32)),
      'y': base64UrlNoPad(_bigIntToBytes(q.y!.toBigInteger()!, 32)),
    });
  }


  Uint8List sign(List<int> message) {
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(true, PrivateKeyParameter<ECPrivateKey>(_privateKey));
    final signature = signer.generateSignature(Uint8List.fromList(message)) as ECSignature;
    return Uint8List.fromList([
      ..._bigIntToBytes(signature.r, 32),
      ..._bigIntToBytes(signature.s, 32),
    ]);
  }


  bool verify(List<int> message, List<int> signature) {
    if (signature.length != 64) return false;
    final verifier = ECDSASigner(SHA256Digest())
      ..init(false, PublicKeyParameter<ECPublicKey>(_publicKey));
    return verifier.verifySignature(
      Uint8List.fromList(message),
      ECSignature(
        _bytesToBigInt(signature.sublist(0, 32)),
        _bytesToBigInt(signature.sublist(32)),
      ),
    );
  }
}

/// Base64url without `=` padding, as the API expects.
String base64UrlNoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

SecureRandom _secureRandom() {
  final random = Random.secure();
  final seed = Uint8List.fromList(
    List<int>.generate(32, (_) => random.nextInt(256)),
  );
  return FortunaRandom()..seed(KeyParameter(seed));
}

BigInt _bytesToBigInt(List<int> bytes) {
  var result = BigInt.zero;
  for (final byte in bytes) {
    result = (result << 8) | BigInt.from(byte);
  }
  return result;
}

Uint8List _bigIntToBytes(BigInt value, int length) {
  final result = Uint8List(length);
  var remaining = value;
  for (var i = length - 1; i >= 0; i--) {
    result[i] = (remaining & BigInt.from(0xff)).toInt();
    remaining = remaining >> 8;
  }
  if (remaining != BigInt.zero) {
    throw ArgumentError('The number does not fit in $length bytes.');
  }
  return result;
}
