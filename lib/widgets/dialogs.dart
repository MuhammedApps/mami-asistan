import 'package:flutter/material.dart';

Future<bool> confirmDialog(BuildContext context, String title, String message,
    {String ok = 'Onayla'}) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(message)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Vazgeç')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true), child: Text(ok)),
          ],
        ),
      ) ??
      false;
}

Future<String?> textDialog(BuildContext context, String title,
    {String hint = '', String initial = '', bool secret = false}) {
  return showDialog<String>(
      context: context,
      builder: (context) =>
          _TextDialog(
              title: title, hint: hint, initial: initial, secret: secret));
}

class _TextDialog extends StatefulWidget {
  const _TextDialog(
      {required this.title,
      required this.hint,
      required this.initial,
      required this.secret});
  final String title, hint, initial;
  final bool secret;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _text.text.trim();
    Navigator.pop(context, value.isEmpty ? null : value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: _text,
            autofocus: true,
            obscureText: widget.secret,
            minLines: 1,
            maxLines: widget.secret ? 1 : 5,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(hintText: widget.hint),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Vazgeç')),
          FilledButton(onPressed: _submit, child: const Text('Tamam')),
        ],
      );
}
