import 'package:material_ui/material_ui.dart';

import '../settings/rider_profile.dart';

/// Female or male, side by side. Nothing is picked until it is tapped.
class SexPicker extends StatelessWidget {
  const SexPicker({super.key, required this.value, required this.onChanged});

  final Sex? value;
  final void Function(Sex) onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      spacing: 10,
      children: [
        for (final (sex, words) in const [
          (Sex.female, 'Female'),
          (Sex.male, 'Male'),
        ])
          Expanded(
            child: Semantics(
              selected: sex == value,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  foregroundColor: Colors.white,
                  backgroundColor: sex == value
                      ? colors.primary.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.06),
                  side: BorderSide(
                    width: 2,
                    color: sex == value ? colors.primary : Colors.transparent,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onPressed: () => onChanged(sex),
                child: Text(words),
              ),
            ),
          ),
      ],
    );
  }
}
