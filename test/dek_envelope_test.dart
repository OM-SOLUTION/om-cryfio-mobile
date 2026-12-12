import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/crypto/dek_envelope.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';

void main() {
  final crypto = IdentityCrypto();
  final envelopes = DekEnvelope();
  final dek = Uint8List.fromList(List.generate(32, (i) => i + 1));
  const account = '11111111-2222-3333-4444-555555555555';

  test(
    'an envelope opens with the recipient key and gives back the DEK',
    () async {
      final identity = await crypto.generateIdentity();
      final envelope = await envelopes.seal(
        dek: dek,
        recipientPublicKey: identity.publicKey,
        recipientAccountId: account,
      );

      expect(envelope.length, DekEnvelope.length);
      expect(envelope[0], DekEnvelope.version);
      expect(
        await envelopes.open(
          envelope: envelope,
          identity: identity,
          accountId: account,
        ),
        dek,
      );
    },
  );

  test('every envelope is different, even for the same DEK and key', () async {
    final identity = await crypto.generateIdentity();
    final a = await envelopes.seal(
      dek: dek,
      recipientPublicKey: identity.publicKey,
      recipientAccountId: account,
    );
    final b = await envelopes.seal(
      dek: dek,
      recipientPublicKey: identity.publicKey,
      recipientAccountId: account,
    );

    expect(a, isNot(b));
  });

  test('the DEK is not visible in the envelope', () async {
    final identity = await crypto.generateIdentity();
    final envelope = await envelopes.seal(
      dek: dek,
      recipientPublicKey: identity.publicKey,
      recipientAccountId: account,
    );

    expect(
      String.fromCharCodes(envelope).contains(String.fromCharCodes(dek)),
      isFalse,
    );
  });

  test('another key cannot open it', () async {
    final owner = await crypto.generateIdentity();
    final other = await crypto.generateIdentity();
    final envelope = await envelopes.seal(
      dek: dek,
      recipientPublicKey: owner.publicKey,
      recipientAccountId: account,
    );

    expect(
      envelopes.open(envelope: envelope, identity: other, accountId: account),
      throwsA(isA<DekEnvelopeException>()),
    );
  });

  test('another account id cannot open it', () async {
    final identity = await crypto.generateIdentity();
    final envelope = await envelopes.seal(
      dek: dek,
      recipientPublicKey: identity.publicKey,
      recipientAccountId: account,
    );

    expect(
      envelopes.open(
        envelope: envelope,
        identity: identity,
        accountId: 'aaaaaaaa-2222-3333-4444-555555555555',
      ),
      throwsA(isA<DekEnvelopeException>()),
    );
  });

  test('a changed byte anywhere is refused', () async {
    final identity = await crypto.generateIdentity();
    final envelope = await envelopes.seal(
      dek: dek,
      recipientPublicKey: identity.publicKey,
      recipientAccountId: account,
    );

    // Skip the version byte: it has its own error.
    for (var i = 1; i < envelope.length; i++) {
      final changed = Uint8List.fromList(envelope)..[i] ^= 0x01;
      await expectLater(
        envelopes.open(
          envelope: changed,
          identity: identity,
          accountId: account,
        ),
        throwsA(isA<DekEnvelopeException>()),
        reason: 'byte $i',
      );
    }
  });

  test('a wrong size or version is refused', () async {
    final identity = await crypto.generateIdentity();
    final envelope = await envelopes.seal(
      dek: dek,
      recipientPublicKey: identity.publicKey,
      recipientAccountId: account,
    );

    for (final bad in [
      Uint8List.sublistView(envelope, 0, envelope.length - 1),
      Uint8List.fromList([...envelope, 0]),
      Uint8List.fromList(envelope)..[0] = 2,
      Uint8List(0),
    ]) {
      await expectLater(
        envelopes.open(envelope: bad, identity: identity, accountId: account),
        throwsA(isA<DekEnvelopeException>()),
      );
    }
  });

  test(
    'a DEK or public key of the wrong size is refused when sealing',
    () async {
      final identity = await crypto.generateIdentity();

      await expectLater(
        envelopes.seal(
          dek: List.filled(31, 1),
          recipientPublicKey: identity.publicKey,
          recipientAccountId: account,
        ),
        throwsA(isA<DekEnvelopeException>()),
      );
      await expectLater(
        envelopes.seal(
          dek: dek,
          recipientPublicKey: Uint8List(31),
          recipientAccountId: account,
        ),
        throwsA(isA<DekEnvelopeException>()),
      );
    },
  );
}
