import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/blurred_shapes_backdrop.dart';

/// The page frame of the sign-in and registration screens: a back arrow at the
/// top, a one-line headline with a short line under it, the [children], and
/// the [bottom] line (for example "Already have an account?") at the very
/// bottom of the screen. When the content is short, the free room goes above
/// the headline and between the content and the bottom line; when it is long
/// or the keyboard is open, the page scrolls.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.titleLead,
    required this.titleAccent,
    required this.children,
    this.subtitle,
    this.onBack,
    this.backdropVariant = 0,
    this.bottom,
    this.topGap = 0.04,
  });

  /// The most room the content takes, so it does not stretch on a tablet.
  static const maxContentWidth = 440.0;

  /// The headline stops growing with the system text size here.
  static const maxHeadlineTextScale = 1.3;

  /// First line of the headline, in the normal text color.
  final String titleLead;

  /// Last line of the headline, in the accent color.
  final String titleAccent;
  final String? subtitle;

  /// The content under the headline: banners, fields and the main button.
  final List<Widget> children;

  /// Called by the back arrow. Without it there is no arrow.
  final VoidCallback? onBack;

  /// Which arrangement of the background circles to use, so screens differ.
  final int backdropVariant;

  /// The line pinned to the bottom of the screen.
  final Widget? bottom;

  /// Empty room above the headline, as a share of the screen's height (never
  /// less than the back arrow's own spacing). A larger number pushes the
  /// headline down.
  final double topGap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          BlurredShapesBackdrop.corners(variant: backdropVariant),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, viewport) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: viewport.maxHeight),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: maxContentWidth,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.sm,
                            AppSpacing.lg,
                            AppSpacing.sm,
                          ),
                          // Short content leaves the free room between the content
                          // and the bottom line; long content scrolls.
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: viewport.maxHeight - 2 * AppSpacing.sm,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (onBack != null)
                                      _BackRow(onBack: onBack!),
                                    SizedBox(
                                      height:
                                          AppSpacing.sm +
                                          viewport.maxHeight * topGap,
                                    ),
                                    _Hero(
                                      lead: titleLead,
                                      accent: titleAccent,
                                      subtitle: subtitle,
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    ...children,
                                  ],
                                ),
                                if (bottom != null) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  bottom!,
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The back arrow, in a row of its own at the start of the page.
class _BackRow extends StatelessWidget {
  const _BackRow({required this.onBack});

  final VoidCallback onBack;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        // The icon sits in the middle of its 48 circle; the whole button moves
        // left so the arrow lines up with the text below.
        child: Transform.translate(
          offset: const Offset(-12, 0),
          child: IconButton(
            tooltip: 'Back',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
            style: IconButton.styleFrom(fixedSize: const Size.square(height)),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.lead,
    required this.accent,
    required this.subtitle,
  });

  final String lead;
  final String accent;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final headline = theme.textTheme.titleLarge?.copyWith(
      // The neutral ink on a light theme (not the palette's navy), the normal
      // text color on a dark one.
      color: scheme.brightness == Brightness.light
          ? AppColors.ink
          : scheme.onSurface,
      fontWeight: FontWeight.w700,
      height: 1.1,
    );

    // One line in one color; a very long one wraps instead of overflowing.
    final title = MediaQuery.withClampedTextScaling(
      maxScaleFactor: AuthScaffold.maxHeadlineTextScale,
      child: Semantics(
        header: true,
        container: true,
        label: '$lead $accent',
        excludeSemantics: true,
        child: Text('$lead $accent', style: headline),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        if (subtitle != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            subtitle!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
