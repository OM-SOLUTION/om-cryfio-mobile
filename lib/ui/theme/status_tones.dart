import 'package:flutter/material.dart';

/// The colors of one kind of status message (a banner or toast): a soft
/// background, a lighter tile behind the icon, a strong color for the icon, and
/// quiet colors for the description and the close button. The title uses the
/// theme's own text color.
@immutable
class StatusTone {
  const StatusTone({
    required this.background,
    required this.tile,
    required this.accent,
    required this.description,
    required this.close,
  });

  /// Behind the whole message.
  final Color background;

  /// The small rounded square the icon sits on.
  final Color tile;

  /// The icon, and the glow behind the close button when it is pressed.
  final Color accent;

  /// The second line, under the title.
  final Color description;

  /// The close button's cross.
  final Color close;

  static StatusTone lerp(StatusTone a, StatusTone b, double t) => StatusTone(
    background: Color.lerp(a.background, b.background, t)!,
    tile: Color.lerp(a.tile, b.tile, t)!,
    accent: Color.lerp(a.accent, b.accent, t)!,
    description: Color.lerp(a.description, b.description, t)!,
    close: Color.lerp(a.close, b.close, t)!,
  );
}

/// The [StatusTone] of each kind of status message, for the light and the dark
/// theme. Every text color reads on its background with at least 4.5:1
/// contrast, and every icon and cross with at least 3:1
/// (`test/status_banner_test.dart` checks it).
@immutable
class StatusTones extends ThemeExtension<StatusTones> {
  const StatusTones({
    required this.neutral,
    required this.info,
    required this.success,
    required this.warning,
    required this.error,
  });

  /// The default state: grey.
  final StatusTone neutral;

  /// A secondary state: soft blue.
  final StatusTone info;

  /// Green.
  final StatusTone success;

  /// Orange.
  final StatusTone warning;

  /// Red.
  final StatusTone error;

  static const light = StatusTones(
    neutral: StatusTone(
      background: Color(0xFFE6E6E6),
      tile: Color(0xFFF4F4F4),
      accent: Color(0xFF555555),
      description: Color(0xFF5F5F5F),
      close: Color(0xFF6B6B6B),
    ),
    info: StatusTone(
      background: Color(0xFFECF0FE),
      tile: Color(0xFFFAFBFF),
      accent: Color(0xFF3F63E8),
      description: Color(0xFF555D75),
      close: Color(0xFF666E86),
    ),
    success: StatusTone(
      background: Color(0xFFE6F5EE),
      tile: Color(0xFFF6FBF9),
      accent: Color(0xFF138A5B),
      description: Color(0xFF4F5F57),
      close: Color(0xFF61716A),
    ),
    warning: StatusTone(
      background: Color(0xFFFDF1E4),
      tile: Color(0xFFFFF9F2),
      accent: Color(0xFFC26500),
      description: Color(0xFF6A5B4B),
      close: Color(0xFF77685A),
    ),
    error: StatusTone(
      background: Color(0xFFFBEDE9),
      tile: Color(0xFFFFF8F6),
      accent: Color(0xFFD6452B),
      description: Color(0xFF6C5752),
      close: Color(0xFF7B6660),
    ),
  );

  static const dark = StatusTones(
    neutral: StatusTone(
      background: Color(0xFF2B2B2E),
      tile: Color(0xFF38383C),
      accent: Color(0xFFC8C8CC),
      description: Color(0xFFB4B4B9),
      close: Color(0xFF9A9AA0),
    ),
    info: StatusTone(
      background: Color(0xFF1F2742),
      tile: Color(0xFF2A3354),
      accent: Color(0xFF8FA6FF),
      description: Color(0xFFAEB6D1),
      close: Color(0xFF98A0BC),
    ),
    success: StatusTone(
      background: Color(0xFF17322A),
      tile: Color(0xFF21443A),
      accent: Color(0xFF4FD4A0),
      description: Color(0xFFA9C4B8),
      close: Color(0xFF8FAEA1),
    ),
    warning: StatusTone(
      background: Color(0xFF3A2B17),
      tile: Color(0xFF4A3920),
      accent: Color(0xFFFFB052),
      description: Color(0xFFCDB9A0),
      close: Color(0xFFB09C82),
    ),
    error: StatusTone(
      background: Color(0xFF3D2220),
      tile: Color(0xFF502F2C),
      accent: Color(0xFFFF8470),
      description: Color(0xFFD2B3AD),
      close: Color(0xFFB89690),
    ),
  );

  @override
  StatusTones copyWith({
    StatusTone? neutral,
    StatusTone? info,
    StatusTone? success,
    StatusTone? warning,
    StatusTone? error,
  }) => StatusTones(
    neutral: neutral ?? this.neutral,
    info: info ?? this.info,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
  );

  @override
  StatusTones lerp(ThemeExtension<StatusTones>? other, double t) {
    if (other is! StatusTones) return this;
    return StatusTones(
      neutral: StatusTone.lerp(neutral, other.neutral, t),
      info: StatusTone.lerp(info, other.info, t),
      success: StatusTone.lerp(success, other.success, t),
      warning: StatusTone.lerp(warning, other.warning, t),
      error: StatusTone.lerp(error, other.error, t),
    );
  }
}
