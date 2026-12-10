import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/app/app.dart';

// The room the status bar took (36 logical pixels on the test phone). It is
// hidden now, but the app keeps that much margin at the top, with its own
// background in it. The bottom has no margin: the bar sits at the very bottom.
const _statusBarMargin = 36.0;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Hides the status bar (time, notifications) and the navigation buttons. A
  // swipe from the screen's edge shows them for a moment, then they go again.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const ProviderScope(child: OmCryfioApp(topMargin: _statusBarMargin)));
}
