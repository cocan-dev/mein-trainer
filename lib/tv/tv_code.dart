import 'package:material_ui/material_ui.dart';

import 'tv_app.dart';

/// Shows the code to type on a phone that wants to show rides here. Only
/// someone who can see this screen can pair. The remote can cancel.
class TvCode extends StatelessWidget {
  const TvCode(this.pairing, {super.key});

  final TvPairing pairing;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x8a000000),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          width: 880,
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
                  'Col du Sofa',
                  style: TextStyle(
                    color: Color(0xff4ade80),
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '“${pairing.name}” wants to show rides here',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 48,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Type this code on the phone:',
                  style: TextStyle(color: Color(0xffc3bfd8), fontSize: 30),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x1affffff),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      pairing.code,
                      softWrap: false,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 72,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'It works once, for 2 minutes.',
                  style: TextStyle(color: Color(0xffc3bfd8), fontSize: 30),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  autofocus: true,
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
                  onPressed: pairing.cancel,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
