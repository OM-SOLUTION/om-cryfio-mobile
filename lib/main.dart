import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/app/dev_tools.dart';
import 'package:om_cryfio/core/network/provider_retry.dart';
import 'package:om_cryfio/features/maintenance/application/maintenance_provider.dart';

const _statusBarMargin = 36.0;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // Portrait only: the screens are laid out for an upright phone.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Waits at most 3 s, and carries on as usual without a usable answer.
  final maintenance = await createMaintenanceService().check();
  runApp(
    ProviderScope(
      retry: retryOnlyLostConnections,
      overrides: [
        initialMaintenanceProvider.overrideWithValue(maintenance),
        ...devPreviewOverrides(),
      ],
      child: const OmCryfioApp(topMargin: _statusBarMargin),
    ),
  );
}
