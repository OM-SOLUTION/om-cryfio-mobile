import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/api_providers.dart';

/// In debug builds, the server address the app tried, so a wrong one is easy to
/// spot when a debug build is pointed at a development server (on a phone,
/// "localhost" is the phone itself unless the port is forwarded with
/// `adb reverse`; see the README). Draws nothing in release builds, which
/// always use the production server.
class ServerAddressHint extends ConsumerWidget {
  const ServerAddressHint({super.key, this.show = kDebugMode});

  final bool show;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!show) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final address = ref.watch(apiClientProvider).dio.options.baseUrl;
    return Text(
      'Debug: the app tried $address',
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
