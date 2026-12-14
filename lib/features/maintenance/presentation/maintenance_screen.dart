import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/maintenance/application/maintenance_provider.dart';
import 'package:om_cryfio/features/maintenance/presentation/maintenance_art.dart';

/// Shown instead of the app while the backend is in maintenance: the checkered
/// band on top, the message from the maintenance API, and the road sign at the
/// bottom, placed as in `design/maintenance-01.svg` (light) and `-02` (dark).
class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});

  /// Shown when the API sends no message.
  static const fallbackMessage =
      'We are having maintenance\nWe will be back soon';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = ref.watch(maintenanceProvider).message?.trim();
    final palette = MaintenancePalette.of(Theme.of(context).brightness);

    return Scaffold(
      backgroundColor: palette.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          // One design unit, so the whole page fits the screen.
          final unit = math.min(
            size.width / maintenanceViewBox.width,
            size.height / maintenanceViewBox.height,
          );
          final artTop =
              size.height -
              (maintenanceViewBox.height - maintenanceArtTop) * unit;

          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: MaintenancePainter(palette)),
              ),
              Positioned(
                top: maintenanceBandHeight * unit,
                bottom: size.height - artTop,
                left: 100 * unit,
                right: 100 * unit,
                child: Align(
                  alignment: const Alignment(0, 0.2),
                  // A long message or large text scrolls inside its space.
                  child: SingleChildScrollView(
                    child: Text(
                      message == null || message.isEmpty
                          ? fallbackMessage
                          : message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 72 * unit,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
