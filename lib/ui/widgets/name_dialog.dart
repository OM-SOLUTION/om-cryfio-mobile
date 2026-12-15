import 'package:flutter/material.dart';

/// Asks for the name of a file or folder and pops it, trimmed, or nothing on
/// Cancel. An empty name or one longer than [maxLength] is refused in the
/// dialog. Used to make a folder and to rename an item.
class NameDialog extends StatefulWidget {
  const NameDialog({
    super.key,
    required this.title,
    required this.actionLabel,
    this.initialName = '',
    this.keepExtension = false,
  });

  /// The most characters a name can have, as the backend allows.
  static const maxLength = 255;

  final String title;

  /// The label of the button that confirms, such as "Create" or "Rename".
  final String actionLabel;

  /// The name the field starts with, all selected.
  final String initialName;

  /// Selects only the part before the last dot of [initialName], so typing
  /// keeps a file's extension. A name that starts with its only dot (".env")
  /// or ends with it is selected whole.
  final bool keepExtension;

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final name = widget.initialName;
    final dot = name.lastIndexOf('.');
    final end = widget.keepExtension && dot > 0 && dot < name.length - 1
        ? dot
        : name.length;
    _controller = TextEditingController.fromValue(
      TextEditingValue(
        text: name,
        selection: TextSelection(baseOffset: 0, extentOffset: end),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name.');
    } else if (name.length > NameDialog.maxLength) {
      setState(
        () => _error =
            'A name can have ${NameDialog.maxLength} characters at most.',
      );
    } else {
      Navigator.pop(context, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: 'Name', errorText: _error),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.actionLabel)),
      ],
    );
  }
}
