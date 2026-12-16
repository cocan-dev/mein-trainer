/// The phone's switch for showing rides on the TV.
library;

import 'package:material_ui/material_ui.dart';

import 'tv_link.dart';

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

/// Lies over the whole app while the TV asks whether this phone may show
/// rides on it, to say where to look and what to press.
class TvAskingCover extends StatelessWidget {
  const TvAskingCover({super.key, required this.link, required this.child});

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
          if (status == TvStatus.asking) _LookAtTv(onCancel: link.stop),
        ],
      ),
    );
  }
}

class _LookAtTv extends StatelessWidget {
  const _LookAtTv({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 72,
                    backgroundColor: theme.colorScheme.primary.withValues(
                      alpha: 0.14,
                    ),
                    child: Icon(
                      Icons.tv,
                      size: 64,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Look at your TV',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Press OK on the TV remote to allow this phone.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 40),
                  TextButton(onPressed: onCancel, child: const Text('Cancel')),
                ],
              ),
            ),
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
          TvStatus.asking => line(Icons.tv, 'Look at your TV', [
            button('Cancel', link.stop),
          ]),
          TvStatus.refused => line(
            Icons.tv_off,
            'Your TV didn’t allow this phone',
            [button('Try again', link.show), button('Close', link.stop)],
          ),
          TvStatus.outdated => line(
            Icons.tv_off,
            'Update Mein Trainer on your TV',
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
