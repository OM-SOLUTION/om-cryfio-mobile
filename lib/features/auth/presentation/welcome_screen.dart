import 'package:flutter/material.dart';

import 'package:om_cryfio/features/account_deletion/presentation/deletion_notice_banner.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/auth_scaffold.dart';
import 'package:om_cryfio/ui/widgets/blurred_shapes_backdrop.dart';
import 'package:om_cryfio/ui/widgets/dark_pill_button.dart';
import 'package:om_cryfio/ui/widgets/om_cryfio_logo.dart';

/// The first screen a signed-out user sees: soft brand-colored shapes at the
/// top with room for an illustration on them, then the welcome message and the two ways in.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.onLogin,
    required this.onRegister,
    this.illustration,
  });

  final VoidCallback onLogin;
  final VoidCallback onRegister;

  /// What fills the space above the message. Empty for now.
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final headline = theme.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.1,
    );

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const BlurredShapesBackdrop(),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AuthScaffold.maxContentWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const DeletionNoticeBanner(),
                      // The room for the illustration takes whatever is left.
                      Expanded(
                        child: Center(
                          child:
                              illustration ??
                              const FractionallySizedBox(
                                widthFactor: 0.7,
                                child: OmCryfioLogo(),
                              ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: AuthScaffold.maxHeadlineTextScale,
                        child: Semantics(
                          header: true,
                          container: true,
                          label: 'OM-Cryfio',
                          excludeSemantics: true,
                          child: Text(
                            'OM-Cryfio',
                            textAlign: TextAlign.center,
                            style: headline?.copyWith(color: scheme.primary),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Your files, locked before they leave your phone.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      DarkPillButton(label: 'Log in', onPressed: onLogin),
                      const SizedBox(height: AppSpacing.md),
                      OutlinedButton(
                        onPressed: onRegister,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            DarkPillButton.height,
                          ),
                          padding: DarkPillButton.padding,
                          shape: const StadiumBorder(),
                          side: BorderSide(color: scheme.outlineVariant),
                          foregroundColor: scheme.onSurface,
                          alignment: Alignment.centerLeft,
                        ),
                        child: const Row(
                          children: [
                            Expanded(child: Text('Create an account')),
                            SizedBox(width: AppSpacing.sm),
                            ExcludeSemantics(
                              child: Icon(Icons.chevron_right, size: 22),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
