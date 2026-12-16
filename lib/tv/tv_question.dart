import 'package:material_ui/material_ui.dart';

import 'tv_app.dart';

/// Asks whether a phone may show rides on this TV. Answered with the remote.
class TvQuestion extends StatelessWidget {
  const TvQuestion(this.ask, {super.key});

  final TvAsk ask;

  Widget _answer(String words, bool allowed) => FilledButton(
    autofocus: allowed,
    style: ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 44, vertical: 20),
      ),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Outfit',
          fontSize: 28,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? Colors.white
            : const Color(0x1fffffff),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const Color(0xff11132a)
            : Colors.white,
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: Color(0xff86e3cf), width: 4)
            : BorderSide.none,
      ),
    ),
    onPressed: () => ask.answer(allowed),
    child: Text(words),
  );

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x8a000000),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          width: 780,
          padding: const EdgeInsets.all(48),
          decoration: BoxDecoration(
            color: const Color(0xf011132a),
            borderRadius: BorderRadius.circular(40),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mein Trainer',
                  style: TextStyle(
                    color: Color(0xff4ade80),
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Let “${ask.name}” show rides here?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 52,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'You’ll only be asked once.',
                  style: TextStyle(color: Color(0xffc3bfd8), fontSize: 30),
                ),
                const SizedBox(height: 36),
                Row(
                  spacing: 20,
                  children: [_answer('Yes', true), _answer('No', false)],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
