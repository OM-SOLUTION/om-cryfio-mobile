import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/keys/application/identity_providers.dart';

/// Gives back the open encryption key, asking for the password if it is not
/// open yet (after the app was restarted, for example). Null when the user
/// cancels, or when this phone has no key for the account, which it explains.
Future<IdentityUnlocked?> ensureUnlocked(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(identityProvider);
  if (current is IdentityUnlocked) return current;

  final notifier = ref.read(identityProvider.notifier);
  // Right after login the key is still being opened in the background: wait
  // for that instead of asking for the password again.
  final running = notifier.running;
  if (running != null) {
    final result = await running;
    if (result is IdentityUnlocked) return result;
  }

  if (!await notifier.hasBackup()) {
    if (context.mounted) await _explainNoKey(context);
    return null;
  }
  if (!context.mounted) return null;
  return showDialog<IdentityUnlocked>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _UnlockDialog(),
  );
}

Future<void> _explainNoKey(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('No key on this phone'),
      content: const Text(
        'This account was created somewhere else, so this phone does not have '
        'its encryption key yet. Opening and adding files here will work '
        'once keys can be loaded from your account.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class _UnlockDialog extends ConsumerStatefulWidget {
  const _UnlockDialog();

  @override
  ConsumerState<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends ConsumerState<_UnlockDialog> {
  final _controller = TextEditingController();
  String? _error;
  bool _working = false;
  bool _hidden = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_working) return;
    if (_controller.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    // Let the spinner draw first: opening the key is heavy on the CPU.
    await WidgetsBinding.instance.endOfFrame;

    IdentityState state;
    try {
      state = await ref
          .read(identityProvider.notifier)
          .unlockWithPassword(_controller.text);
    } catch (_) {
      // unlockWithPassword reports failures as a state, but the dialog must
      // never be left with its buttons disabled.
      state = const IdentityUnlockFailed(
        'Your key could not be opened. Try again.',
      );
    }
    if (!mounted) return;

    switch (state) {
      case IdentityUnlocked():
        Navigator.pop(context, state);
      case IdentityUnlockFailed(:final message):
        setState(() {
          _working = false;
          _error = message;
          _controller.clear();
        });
      case IdentityUnavailable():
        Navigator.pop(context);
      default:
        setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Unlock your files'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Enter your password to open your encryption key.'),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            enabled: !_working,
            autofocus: true,
            obscureText: _hidden,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Password',
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_working) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _working ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _working ? null : _submit,
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}
