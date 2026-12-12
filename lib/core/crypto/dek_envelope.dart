import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'package:om_cryfio/core/crypto/identity_crypto.dart';

/// The envelope could not be made or opened: wrong key, wrong account, a
/// changed byte or a format this version does not know.
final class DekEnvelopeException implements Exception {
  const DekEnvelopeException(this.message);

  final String message;

  @override
  String toString() => 'DekEnvelopeException: $message';
}

/// A file version's key (DEK) locked for one account, so the server can keep
/// it without being able to read it. This is `encryptedDek` in the upload and
/// download calls; the backend treats it as opaque bytes.
///
/// Layout, 93 bytes:
///
///     version (1) | ephemeral X25519 public key (32) | nonce (12) |
///     encrypted DEK (32) | tag (16)
///
/// The lock key is X25519 between a fresh one-time key and the recipient's
/// public key, then HKDF-SHA256 with the two public keys as salt and the info
/// `om-cryfio/dek-envelope/v1`. The DEK is encrypted with AES-256-GCM and the
/// AAD `om-cryfio/dek-envelope/v1|account-id:<recipient>`, so an envelope made
/// for one account does not open as another's.
///
/// The `/v1` strings and the layout are part of the wire format: changing them
/// means a new version byte and keeping the old one readable.
final class DekEnvelope {
  static const version = 1;
  static const dekLength = 32;
  static const publicKeyLength = 32;
  static const nonceLength = 12;
  static const tagLength = 16;
  static const length =
      1 + publicKeyLength + nonceLength + dekLength + tagLength;

  static const _info = 'om-cryfio/dek-envelope/v1';

  final X25519 _x25519 = X25519();
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  /// Locks [dek] for [recipientPublicKey] and [recipientAccountId].
  Future<Uint8List> seal({
    required List<int> dek,
    required Uint8List recipientPublicKey,
    required String recipientAccountId,
  }) async {
    if (dek.length != dekLength) {
      throw const DekEnvelopeException('The file key must be 32 bytes.');
    }
    if (recipientPublicKey.length != publicKeyLength) {
      throw const DekEnvelopeException('The public key must be 32 bytes.');
    }

    final ephemeral = await _x25519.newKeyPair();
    final ephemeralPublic = Uint8List.fromList(
      (await ephemeral.extractPublicKey()).bytes,
    );
    final lockKey = await _lockKey(
      shared: await _x25519.sharedSecretKey(
        keyPair: ephemeral,
        remotePublicKey: SimplePublicKey(
          recipientPublicKey,
          type: KeyPairType.x25519,
        ),
      ),
      ephemeralPublic: ephemeralPublic,
      recipientPublic: recipientPublicKey,
    );

    final box = await _aesGcm.encrypt(
      dek,
      secretKey: lockKey,
      nonce: _aesGcm.newNonce(),
      aad: _aad(recipientAccountId),
    );
    return (BytesBuilder(copy: false)
          ..addByte(version)
          ..add(ephemeralPublic)
          ..add(box.nonce)
          ..add(box.cipherText)
          ..add(box.mac.bytes))
        .toBytes();
  }

  /// Opens [envelope] with [identity] (the recipient's key pair) and returns
  /// the DEK. The caller should zero the returned bytes when done.
  Future<Uint8List> open({
    required Uint8List envelope,
    required IdentityKeyPair identity,
    required String accountId,
  }) async {
    if (envelope.length != length || envelope[0] != version) {
      throw const DekEnvelopeException('Unsupported key envelope.');
    }
    var offset = 1;
    Uint8List take(int count) {
      final part = Uint8List.sublistView(envelope, offset, offset + count);
      offset += count;
      return part;
    }

    final ephemeralPublic = take(publicKeyLength);
    final nonce = take(nonceLength);
    final cipherText = take(dekLength);
    final tag = take(tagLength);

    try {
      final lockKey = await _lockKey(
        shared: await _x25519.sharedSecretKey(
          keyPair: identity.toX25519KeyPair(),
          remotePublicKey: SimplePublicKey(
            ephemeralPublic,
            type: KeyPairType.x25519,
          ),
        ),
        ephemeralPublic: ephemeralPublic,
        recipientPublic: identity.publicKey,
      );
      final dek = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(tag)),
        secretKey: lockKey,
        aad: _aad(accountId),
      );
      return Uint8List.fromList(dek);
    } on SecretBoxAuthenticationError {
      throw const DekEnvelopeException(
        'The key envelope could not be opened with this key.',
      );
    }
  }

  Future<SecretKey> _lockKey({
    required SecretKey shared,
    required Uint8List ephemeralPublic,
    required Uint8List recipientPublic,
  }) {
    return _hkdf.deriveKey(
      secretKey: shared,
      nonce: [...ephemeralPublic, ...recipientPublic],
      info: utf8.encode(_info),
    );
  }

  List<int> _aad(String accountId) =>
      utf8.encode('$_info|account-id:$accountId');
}
