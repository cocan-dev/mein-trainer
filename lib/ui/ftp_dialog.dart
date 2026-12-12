import 'package:material_ui/material_ui.dart';

/// Asks for the FTP. Closes with the watts, or null when cancelled.
class FtpDialog extends StatefulWidget {
  const FtpDialog({super.key, this.current});

  final int? current;

  @override
  State<FtpDialog> createState() => _FtpDialogState();
}

class _FtpDialogState extends State<FtpDialog> {
  late final _text = TextEditingController(text: '${widget.current ?? ''}');
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final watts = int.tryParse(_text.text.trim());
    if (watts == null || watts < 50 || watts > 600) {
      setState(() => _error = 'Enter a number from 50 to 600.');
      return;
    }
    Navigator.pop(context, watts);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Your FTP'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          suffixText: 'W',
          helperText: 'The power you can hold for about an hour.',
          helperMaxLines: 2,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
