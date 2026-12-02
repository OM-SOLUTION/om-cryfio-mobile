import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The page frame of the sign-in and registration screens: a two-tone headline
/// with a short line under it, an empty space at the end of the headline's
/// rows (for an illustration later), then the [children].
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.titleLead,
    required this.titleAccent,
    required this.children,
    this.subtitle,
    this.illustration,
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

  /// What goes in the space beside the headline. Empty for now.
  final Widget? illustration;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxContentWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(
                    lead: titleLead,
                    accent: titleAccent,
                    subtitle: subtitle,
                    illustration: illustration,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ...children,
                ],
              ),
            ),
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
    required this.illustration,
  });

  final String lead;
  final String accent;
  final String? subtitle;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);

    final headline = theme.textTheme.headlineLarge?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.1,
    );

    final title = MediaQuery.withClampedTextScaling(
      maxScaleFactor: AuthScaffold.maxHeadlineTextScale,
      child: Semantics(
        header: true,
        container: true,
        label: '$lead $accent',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lead, style: headline?.copyWith(color: scheme.onSurface)),
            Text(accent, style: headline?.copyWith(color: scheme.primary)),
          ],
        ),
      ),
    );

    final text = Column(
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

    // The space for the illustration needs a wide screen and normal text. The
    // headline always gets the full width, so a long line stays on one line.
    final roomForIllustration =
        MediaQuery.sizeOf(context).width >= 360 &&
        scale <= AuthScaffold.maxHeadlineTextScale;
    if (!roomForIllustration) return text;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 150),
      child: Stack(
        children: [
          text,
          if (illustration != null)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.4,
                  child: illustration,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
