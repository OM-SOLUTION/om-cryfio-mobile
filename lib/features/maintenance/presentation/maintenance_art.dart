import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:om_cryfio/features/maintenance/presentation/maintenance_art_paths.dart';
import 'package:om_cryfio/ui/svg_path.dart';

const maintenanceViewBox = Size(1125, 2436);

/// Where the checkered band ends and the road sign begins, in view box units.
const maintenanceBandHeight = 551.2;
const maintenanceArtTop = 1285.0;

/// The colors of the two design files.
@immutable
class MaintenancePalette {
  const MaintenancePalette({
    required this.background,
    required this.band,
    required this.text,
    required this.ground,
    required this.post,
    required this.red,
    required this.pink,
    required this.shade,
  });

  final Color background;
  final Color band;
  final Color text;
  final Color ground;
  final Color post;
  final Color red;
  final Color pink;
  final Color shade;

  static const light = MaintenancePalette(
    background: Color(0xFFD7BE88),
    band: Color(0xFFECE8E3),
    text: Color(0xFF10214C),
    ground: Color(0xFFDBE1FF),
    post: Color(0xFF4A5C93),
    red: Color(0xFFD5577F),
    pink: Color(0xFFFFB0C5),
    shade: Color(0xFF1E1F26),
  );

  static const dark = MaintenancePalette(
    background: Color(0xFF111317),
    band: Color(0xFF1E1F26),
    text: Color(0xFFEBE8E1),
    ground: Color(0xFFB3C4FE),
    post: Color(0xFF334577),
    red: Color(0xFF703345),
    pink: Color(0xFFFFB0C5),
    shade: Color(0xFF1E1F26),
  );

  static MaintenancePalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// Draws the band against the top of the screen and the road sign against the
/// bottom, both at the same scale.
class MaintenancePainter extends CustomPainter {
  MaintenancePainter(this.palette);

  final MaintenancePalette palette;

  static final _band = parseSvgPath(maintenanceBandPath);
  static final _sign = maintenanceSignPaths.map(parseSvgPath).toList();
  static final _faces = maintenanceSignFacePaths.map(parseSvgPath).toList();
  static final _posts = maintenancePostPaths.map(parseSvgPath).toList();
  static final _boards = maintenanceBoardPaths.map(parseSvgPath).toList();
  static final _postShade = parseSvgPath(maintenancePostShadePath);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(
      size.width / maintenanceViewBox.width,
      size.height / maintenanceViewBox.height,
    );
    final left = (size.width - maintenanceViewBox.width * unit) / 2;
    Paint fill(Color color) => Paint()..color = color;

    canvas.drawRect(Offset.zero & size, fill(palette.background));

    // On a screen wider than the design the band repeats to both edges.
    final copies = (left / (maintenanceViewBox.width * unit)).ceil();
    for (var i = -copies; i <= copies; i++) {
      canvas.save();
      canvas.translate(left + i * maintenanceViewBox.width * unit, 0);
      canvas.scale(unit);
      canvas.drawPath(_band, fill(palette.band));
      canvas.restore();
    }

    canvas.save();
    canvas.translate(left, size.height - maintenanceViewBox.height * unit);
    canvas.scale(unit);

    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(562.5, 2200.7),
        width: 801.3,
        height: 99.5,
      ),
      fill(palette.ground),
    );
    canvas.drawRect(
      const Rect.fromLTWH(688.16, 1544.87, 32.21, 655.43),
      fill(palette.post),
    );
    // The triangle, its face, then the exclamation mark on the face.
    canvas.drawPath(_sign.first, fill(palette.red));
    for (final face in _faces) {
      canvas.drawPath(face, fill(palette.pink));
    }
    for (final mark in _sign.skip(1)) {
      canvas.drawPath(mark, fill(palette.red));
    }
    for (final post in _posts) {
      canvas.drawPath(post, fill(palette.post));
    }

    final stripe = Paint()
      ..color = palette.pink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18.27;
    for (var i = 0; i < _boards.length; i++) {
      canvas.drawPath(_boards[i], fill(palette.red));
      canvas.save();
      canvas.clipPath(_boards[i]);
      for (final (x1, y1, x2, y2) in maintenanceStripes[i]) {
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), stripe);
      }
      canvas.restore();
    }
    canvas.drawPath(_postShade, fill(palette.shade));
    canvas.restore();
  }

  @override
  bool shouldRepaint(MaintenancePainter oldDelegate) =>
      oldDelegate.palette != palette;
}
