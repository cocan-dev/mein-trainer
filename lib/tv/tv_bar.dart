/// The phone's switch for showing rides on the TV.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_link.dart';
import 'tv_secret.dart';

/// Hands the link to the TV down to whatever needs it. Without one, nothing
/// about a TV is shown.
class TvScope extends InheritedWidget {
  const TvScope({super.key, required this.link, required super.child});

  final TvLink? link;

  static TvLink? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvScope>()?.link;

  @override
  bool updateShouldNotify(TvScope old) => link != old.link;
}

/// The small button that begins showing rides on the TV. Once it has been
/// pressed, [TvBar] takes over.
class TvButton extends StatelessWidget {
  const TvButton({super.key});

  @override
  Widget build(BuildContext context) {
    final link = TvScope.of(context);
    if (link == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: link.status,
      builder: (context, status, _) => status != TvStatus.off
          ? const SizedBox.shrink()
          : IconButton.filledTonal(
              tooltip: 'Show on TV',
              icon: const Icon(Icons.tv),
              onPressed: link.show,
            ),
    );
  }
}

/// Lies over the whole app while the TV shows a code, to say where to look
/// and take the code.
class TvPairingCover extends StatelessWidget {
  const TvPairingCover({super.key, required this.link, required this.child});

  final TvLink? link;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final link = this.link;
    if (link == null) return child;
    return ValueListenableBuilder(
      valueListenable: link.status,
      child: child,
      builder: (context, status, child) => Stack(
        fit: StackFit.expand,
        children: [
          child!,
          if (status == TvStatus.needsCode) _TypeCode(link: link),
        ],
      ),
    );
  }
}

/// Groups what is typed in fours and keeps it to letters and numbers.
class _CodeFormat extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue now,
  ) {
    var clean = now.text.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    if (clean.length > codeLength) clean = clean.substring(0, codeLength);
    final shown = [
      for (var i = 0; i < clean.length; i += 4)
        clean.substring(i, i + 4 > clean.length ? clean.length : i + 4),
    ].join('-');
    return TextEditingValue(
      text: shown,
      selection: TextSelection.collapsed(offset: shown.length),
    );
  }
}

class _TypeCode extends StatefulWidget {
  const _TypeCode({required this.link});

  final TvLink link;

  @override
  State<_TypeCode> createState() => _TypeCodeState();
}

class _TypeCodeState extends State<_TypeCode> {
  final _field = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final result = await widget.link.tryCode(_field.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = switch (result) {
        CodeResult.fits => null,
        CodeResult.wrong =>
          'That code is not right. Check it on the TV. '
              '${widget.link.triesLeft.value} '
              '${widget.link.triesLeft.value == 1 ? 'try' : 'tries'} left.',
        CodeResult.newCode =>
          'Three wrong tries, so the TV made a new code. Look at the TV and '
              'type the new one.',
        CodeResult.notACode => 'A code has 12 letters and numbers.',
        CodeResult.gone => 'The TV stopped waiting. Try again.',
      };
      if (result == CodeResult.newCode) _field.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Icon(Icons.tv, size: 56, color: theme.colorScheme.primary),
              const SizedBox(height: 20),
              Text(
                'Type the code from your TV',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your TV shows 12 letters and numbers. This pairs the phone '
                'with that TV, and locks everything between them.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _field,
                autofocus: true,
                enabled: !_busy,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [_CodeFormat()],
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.5,
                ),
                decoration: InputDecoration(
                  hintText: 'XXXX-XXXX-XXXX',
                  errorText: _problem,
                  errorMaxLines: 3,
                ),
                onSubmitted: (_) => _pair(),
              ),
              const SizedBox(height: 8),
              Text(
                'Small letters are fine. O counts as 0.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _pair,
                child: Text(_busy ? 'Pairing…' : 'Pair with this TV'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: widget.link.stop,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How it is going with the TV, once it was asked for.
class TvBar extends StatelessWidget {
  const TvBar({super.key});

  @override
  Widget build(BuildContext context) {
    final link = TvScope.of(context);
    if (link == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: link.status,
      builder: (context, status, _) {
        Widget line(IconData icon, String words, List<Widget> buttons) =>
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(
                children: [
                  Icon(icon, size: 22),
                  const SizedBox(width: 12),
                  Expanded(child: Text(words)),
                  ...buttons,
                ],
              ),
            );
        TextButton button(String words, VoidCallback onPressed) =>
            TextButton(onPressed: onPressed, child: Text(words));
        return switch (status) {
          TvStatus.off => const SizedBox.shrink(),
          TvStatus.looking => line(Icons.tv, 'Looking for your TV…', [
            button('Cancel', link.stop),
          ]),
          TvStatus.needsCode => line(Icons.tv, 'Type the code from your TV', [
            button('Cancel', link.stop),
          ]),
          TvStatus.refused => line(
            Icons.tv_off,
            'Your TV didn’t pair with this phone',
            [button('Try again', link.show), button('Close', link.stop)],
          ),
          TvStatus.outdated => line(
            Icons.tv_off,
            'Update Col du Sofa on your TV',
            [button('Try again', link.show), button('Close', link.stop)],
          ),
          TvStatus.connected => line(Icons.connected_tv, 'Showing on your TV', [
            button('Stop', link.stop),
          ]),
          TvStatus.reconnecting => line(Icons.tv, 'Connecting to your TV…', [
            button('Stop', link.stop),
          ]),
          TvStatus.notFound => line(Icons.tv_off, 'No TV found', [
            button('Try again', link.show),
            button('Enter address', () => _askAddress(context, link)),
          ]),
        };
      },
    );
  }

  Future<void> _askAddress(BuildContext context, TvLink link) async {
    final address = await showDialog<String>(
      context: context,
      builder: (_) => const _AddressDialog(),
    );
    if (address != null && address.isNotEmpty) await link.show(at: address);
  }
}

class _AddressDialog extends StatefulWidget {
  const _AddressDialog();

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_field.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text("Your TV's address"),
    content: TextField(
      controller: _field,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(
        hintText: '192.168.1.42',
        helperText: 'On the TV: Settings, Network, your wifi',
      ),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _done, child: const Text('Connect')),
    ],
  );
}
