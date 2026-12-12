import 'package:flutter/widgets.dart';

/// Keeps the room the status bar and the navigation buttons took, now that
/// they are hidden (`SystemUiMode.immersiveSticky`), as empty margin of the
/// page's own background: screens draw behind it, and everything inside a
/// `SafeArea`, an `AppBar` or a `NavigationBar` stays that far from the edge.
///
/// The system reports no padding at all while its bars are hidden (only the
/// camera cutout, if there is one), so [top] and [bottom] are the least padding
/// the app below sees. A bigger real one (a notch, the bars shown) wins.
class SystemBarMargins extends StatelessWidget {
  const SystemBarMargins({
    super.key,
    this.top = 0,
    this.bottom = 0,
    required this.child,
  });

  /// The height the status bar had, in logical pixels.
  final double top;

  /// The height the navigation buttons had, in logical pixels.
  final double bottom;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    EdgeInsets floor(EdgeInsets insets) => insets.copyWith(
      top: insets.top < top ? top : insets.top,
      bottom: insets.bottom < bottom ? bottom : insets.bottom,
    );
    return MediaQuery(
      data: media.copyWith(
        padding: floor(media.padding),
        viewPadding: floor(media.viewPadding),
      ),
      child: child,
    );
  }
}
