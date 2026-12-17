import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/ui/widgets/app_toast.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';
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
///
/// [identityProvider] does not retry by itself, so one failure (no network, a
/// 503 during maintenance) would stay until the app restarts. A provider found
/// in error is loaded again once before giving up.
///
/// It reads the app's providers, not a screen's, so it carries on if the
/// screen that asked closes meanwhile.
Future<FileKey?> ensureFileKey(BuildContext context) async {
  final ref = ProviderScope.containerOf(context, listen: false);
  void say(String text) => AppToast.show(text, kind: StatusKind.error);

  for (var attempt = 1; ; attempt++) {
    try {
      final identity = await ref.read(identityProvider.future);
      if (identity == null) {
        say('Your key is not on this phone. Log out and log in again.');
        return null;
      }
      final account = await ref.read(currentAccountProvider.future);
      return FileKey(identity: identity, accountId: account.accountId);
    } catch (_) {
      if (attempt >= 2) {
        say('Could not open your key. Check your connection and try again.');
        return null;
      }
      // currentAccountProvider watches identityProvider, so invalidating the
      // key loads the account again too.
      if (ref.read(identityProvider).hasError) {
        ref.invalidate(identityProvider);
      } else {
        ref.invalidate(currentAccountProvider);
      }
    }
  }
}
