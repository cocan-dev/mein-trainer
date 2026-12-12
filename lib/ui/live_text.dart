import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Text for a live value. Redraws only when the formatted text changes, not on
/// every packet from the trainer.
class LiveText<T> extends StatefulWidget {
  const LiveText(this.value, this.format, {super.key, this.style});

  final ValueListenable<T> value;
  final String Function(T) format;
  final TextStyle? style;

  @override
  State<LiveText<T>> createState() => _LiveTextState<T>();
}

class _LiveTextState<T> extends State<LiveText<T>> {
  late String _text = widget.format(widget.value.value);

  @override
  void initState() {
    super.initState();
    widget.value.addListener(_update);
  }

  @override
  void didUpdateWidget(LiveText<T> old) {
    super.didUpdateWidget(old);
    old.value.removeListener(_update);
    widget.value.addListener(_update);
    _text = widget.format(widget.value.value);
  }

  @override
  void dispose() {
    widget.value.removeListener(_update);
    super.dispose();
  }

  void _update() {
    final text = widget.format(widget.value.value);
    if (text != _text) setState(() => _text = text);
  }

  @override
  Widget build(BuildContext context) => Text(_text, style: widget.style);
}
