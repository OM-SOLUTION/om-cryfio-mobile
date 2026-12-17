import 'package:flutter/widgets.dart';

import 'package:om_cryfio/ui/widgets/app_toast.dart';

/// For `MaterialApp(builder: toastBuilder)`: puts the toast host round the
/// screen, as the real app does, so a test can see a toast's text.
Widget toastBuilder(BuildContext context, Widget? child) =>
    ToastHost(child: child!);
