import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/presentation/server_address_hint.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';

/// Shown while the app checks for a saved session.
class StartingScreen extends StatelessWidget {
  const StartingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(semanticsLabel: 'Opening OM-Cryfio'),
      ),
    );
  }
}

/// Shown when the saved session could not be checked because the server (or
/// the network) is not reachable. The saved login is kept, so trying again
/// can still work.
class ServerUnavailableScreen extends ConsumerWidget {
  const ServerUnavailableScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Cannot reach the server',
          message: 'Check your connection, then try again.',
          action: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(
                // Runs the check for a saved session again.
                onPressed: () {
                  ref.invalidate(sessionRestoreProvider);
                  // Nothing else listens to it, so start the new check here.
                  ref.read(sessionRestoreProvider);
                },
                child: const Text('Try again'),
              ),
              const SizedBox(height: AppSpacing.md),
              const ServerAddressHint(),
            ],
          ),
        ),
      ),
    );
  }
}
