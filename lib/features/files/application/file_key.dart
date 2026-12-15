import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/application/identity_providers.dart';
import 'package:om_cryfio/features/files/application/uploads_providers.dart';

/// The signed-in account's open key, which wraps and unwraps file keys.
final class FileKey {
  const FileKey({required this.identity, required this.accountId});

  final IdentityKeyPair identity;
  final String accountId;
}

/// The open key, or null (after telling the user why) when there is none. The
/// key is opened when the user signs in, or restored from secure storage after
/// an app restart, so there is no password to ask for here.
Future<FileKey?> ensureFileKey(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    final identity = await ref.read(identityProvider.future);
    if (identity == null) {
      say('Your key is not on this phone. Log out and log in again.');
      return null;
    }
    final account = await ref.read(currentAccountProvider.future);
    return FileKey(identity: identity, accountId: account.accountId);
  } catch (_) {
    say('Could not open your key. Check your connection and try again.');
    return null;
  }
}
