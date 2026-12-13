import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';

/// Wraps a file key (DEK) for one recipient's X25519 identity key, as a
/// sealed box (format v1, 93 bytes):
///
///   version (1) | ephemeral public key (32) | nonce (12) |
///   encrypted DEK (32) | tag (16)
///
/// The wrapping key is HKDF-SHA256 over X25519(ephemeral, recipient), salted
/// with both public keys. The guide says the Android app defines this format,
/// so the web client must copy it exactly.
final class FileKeyEnvelope {
  FileKeyEnvelope({X25519? x25519, AesGcm? aesGcm})
    : _x25519 = x25519 ?? X25519(),
      _aesGcm = aesGcm ?? AesGcm.with256bits();

  static const version = 1;
  static const length = 1 + 32 + 12 + 32 + 16;
  static final _info = utf8.encode('om-cryfio/file-key-envelope/v1');
  final X25519 _x25519;
  final AesGcm _aesGcm;

  /// Wraps [fileKey] so only the owner of [recipientPublicKey] can open it.
  Future<Uint8List> wrap({
    required SecretKey fileKey,
    required List<int> recipientPublicKey,
  }) async {
    if (recipientPublicKey.length != 32) {
      throw ArgumentError('An X25519 public key is 32 bytes.');
    }
    final dek = await fileKey.extractBytes();
    if (dek.length != 32) {
      throw ArgumentError('A file key is 32 bytes.');
    }
    final ephemeral = await _x25519.newKeyPair();
    final ephemeralPublic = (await ephemeral.extractPublicKey()).bytes;
    final wrappingKey = await _wrappingKey(
      keyPair: ephemeral,
      otherPublicKey: recipientPublicKey,
      ephemeralPublicKey: ephemeralPublic,
      recipientPublicKey: recipientPublicKey,
    );
    final box = await _aesGcm.encrypt(
      dek,
      secretKey: wrappingKey,
      aad: _aad(ephemeralPublic, recipientPublicKey),
    );
    return Uint8List.fromList([
      version,
      ...ephemeralPublic,
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  }

  /// Opens an envelope made by [wrap] with the recipient's identity key.
  /// Throws a [FormatException] for a malformed envelope and a
  /// [SecretBoxAuthenticationError] for the wrong key or a tampered one.
  Future<SecretKey> unwrap({
    required List<int> envelope,
    required IdentityKeyPair recipient,
  }) async {
    if (envelope.length != length || envelope[0] != version) {
      throw const FormatException('Unsupported file key envelope.');
    }
    final ephemeralPublic = envelope.sublist(1, 33);
    final nonce = envelope.sublist(33, 45);
    final cipherText = envelope.sublist(45, 77);
    final mac = envelope.sublist(77, 93);
    final wrappingKey = await _wrappingKey(
      keyPair: recipient.toX25519KeyPair(),
      otherPublicKey: ephemeralPublic,
      ephemeralPublicKey: ephemeralPublic,
      recipientPublicKey: recipient.publicKey,
    );
    final dek = await _aesGcm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: wrappingKey,
      aad: _aad(ephemeralPublic, recipient.publicKey),
    );
    return SecretKey(dek);
  }

  Future<SecretKey> _wrappingKey({
    required KeyPair keyPair,
    required List<int> otherPublicKey,
    required List<int> ephemeralPublicKey,
    required List<int> recipientPublicKey,
  }) async {
    final shared = await _x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: SimplePublicKey(
        otherPublicKey,
        type: KeyPairType.x25519,
      ),
    );
    final sharedBytes = await shared.extractBytes();
    if (sharedBytes.every((byte) => byte == 0)) {
      throw const FormatException('Invalid X25519 public key.');
    }
    return Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: [...ephemeralPublicKey, ...recipientPublicKey],
      info: _info,
    );
  }

  static List<int> _aad(List<int> ephemeralPublic, List<int> recipientPublic) =>
      [version, ...ephemeralPublic, ...recipientPublic];
}
