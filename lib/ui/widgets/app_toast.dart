import 'dart:async';

import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

/// A short message that slides up from the bottom, stays a few seconds and
/// leaves on its own, or when the user flings it sideways or down (like the
/// phone's own toasts). Show one with [AppToast.show]; it needs no context, so
/// it can be called after an `await` too. One shows at a time: a new one
/// replaces the old.
///
/// It looks like a [StatusBanner]. Nothing in a screen's layout is kept for it:
/// it floats over the screen, above the bottom bar and the Add button on the
/// screens that have them (see [ToastInset]).
abstract final class AppToast {
  static final _current = ValueNotifier<_ToastData?>(null);
  static var _counter = 0;

  /// Shows [message]. [title] is a bold line above it. [onClosed] is called
  /// once the toast has gone, however it went (not when it is replaced by
  /// another toast of the same [id]); [action] adds a button, such as "Undo".
  static void show(
    String message, {
    StatusKind kind = StatusKind.neutral,
    String? title,
    bool titleIsFileName = false,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onClosed,
    Duration? duration,
  }) {
    final data = _ToastData(
      id: ++_counter,
      message: message,
      kind: kind,
      title: title,
      titleIsFileName: titleIsFileName,
      actionLabel: actionLabel,
      onAction: onAction,
      onClosed: onClosed,
      shownFor:
          duration ??
          (actionLabel != null || title != null || message.length > 70
              ? const Duration(seconds: 6)
              : const Duration(seconds: 4)),
    );
    // The host starts the clock once the toast is on screen.
    _current.value = data;
  }

  /// Takes the toast away now, if there is one.
  static void hide() {
    final data = _current.value;
    if (data != null) _close(data.id);
  }

  static void _close(int id) {
    final data = _current.value;
    if (data == null || data.id != id) return;
    _current.value = null;
    data.onClosed?.call();
  }

  /// Forgets everything; for tests.
  static void reset() {
    _current.value = null;
  }
}

class _ToastData {
  const _ToastData({
    required this.id,
    required this.message,
    required this.kind,
    this.title,
    this.titleIsFileName = false,
    this.actionLabel,
    this.onAction,
    this.onClosed,
    required this.shownFor,
  });

  final int id;
  final Duration shownFor;
  final String message;
  final StatusKind kind;
  final String? title;
  final bool titleIsFileName;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClosed;
}

/// How far above the screen's bottom the toast rests. A screen with a bar and
/// a button at the bottom raises it by wrapping itself in a [ToastInset].
abstract final class ToastLayout {
  static const margin = AppSpacing.md;

  /// The extra room above [margin], 0 when nothing sits at the bottom.
  static final inset = ValueNotifier<double>(0);
}

/// Raises the toasts by [inset] while it is in the tree: the logged-in frame
/// uses it to keep them above the bottom bar and the Add button.
class ToastInset extends StatefulWidget {
  const ToastInset({super.key, required this.inset, required this.child});

  final double inset;
  final Widget child;

  @override
  State<ToastInset> createState() => _ToastInsetState();
}

class _ToastInsetState extends State<ToastInset> {
  @override
  void initState() {
    super.initState();
    _set();
  }

  @override
  void didUpdateWidget(ToastInset old) {
    super.didUpdateWidget(old);
    _set();
  }

  void _set() {
    // Not during a build: the host listens to this.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ToastLayout.inset.value = widget.inset;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ToastLayout.inset.value = 0;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Draws the toasts over the app. Put it once, around the router's child.
class ToastHost extends StatefulWidget {
  const ToastHost({super.key, required this.child});

  final Widget child;

  /// How long the slide up and away takes.
  static const duration = Duration(milliseconds: 260);

  @override
  State<ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<ToastHost> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    AppToast._current.addListener(_changed);
  }

  /// Each toast gets its own clock; a new one restarts it.
  void _changed() {
    _timer?.cancel();
    final data = AppToast._current.value;
    if (data != null) {
      _timer = Timer(data.shownFor, () => AppToast._close(data.id));
    }
  }

  @override
  void dispose() {
    AppToast._current.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const duration = ToastHost.duration;
    final child = widget.child;
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          left: ToastLayout.margin,
          right: ToastLayout.margin,
          bottom: 0,
          child: ValueListenableBuilder<double>(
            valueListenable: ToastLayout.inset,
            builder: (context, inset, _) {
              final media = MediaQuery.of(context);
              // Above the keyboard when it is open.
              final floor = media.viewInsets.bottom > media.padding.bottom
                  ? media.viewInsets.bottom
                  : media.padding.bottom;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: floor + ToastLayout.margin + inset,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: ValueListenableBuilder<_ToastData?>(
                      valueListenable: AppToast._current,
                      builder: (context, data, _) => AnimatedSwitcher(
                        duration: duration,
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 1),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: data == null
                            ? const SizedBox.shrink(key: ValueKey(0))
                            : _ToastCard(key: ValueKey(data.id), data: data),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.data});

  final _ToastData data;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final action = data.actionLabel;

    // Flung away sideways, as a phone's toast or notification is.
    return Dismissible(
      key: ValueKey('toast-${data.id}'),
      direction: DismissDirection.horizontal,
      onDismissed: (_) => AppToast._close(data.id),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(StatusBanner.radius),
          boxShadow: [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: StatusBanner(
            kind: data.kind,
            title: data.title,
            titleIsFileName: data.titleIsFileName,
            message: data.message,
            footer: action == null
                ? null
                : Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () {
                        data.onAction?.call();
                        AppToast._close(data.id);
                      },
                      child: Text(action),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
