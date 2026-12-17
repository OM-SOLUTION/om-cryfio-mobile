import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/app/router.dart';
import 'package:om_cryfio/app/system_bar_margins.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/theme/theme_mode_provider.dart';
import 'package:om_cryfio/ui/widgets/app_toast.dart';

class OmCryfioApp extends ConsumerWidget {
  const OmCryfioApp({super.key, this.topMargin = 0});

  /// The least room kept at the top of the screen, where the status bar was
  /// before it was hidden (see [SystemBarMargins]). Tests leave it at 0;
  /// `main` sets the real value. There is no bottom margin: the bottom bar
  /// sits at the very bottom, where the navigation buttons were.
  final double topMargin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'OM-Cryfio',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => SystemBarMargins(
        top: topMargin,
        child: ToastHost(child: child!),
      ),
    );
  }
}
