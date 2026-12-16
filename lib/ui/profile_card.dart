import 'package:material_ui/material_ui.dart';

import '../settings/rider_profile.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import 'ride_library.dart';
import 'sex_picker.dart';

/// What the rider has said about themselves, on the Ride tab. Tapping it opens
/// a panel to change it.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.library,
    required this.settings,
    required this.trainer,
  });

  final RideLibrary library;
  final SettingsStore settings;
  final TrainerController trainer;

  Future<void> _edit(BuildContext context) async {
    final entered = await showModalBottomSheet<(RiderProfile, int?)>(
      context: context,
      showDragHandle: true,
      // Tall enough to stay above the keyboard.
      isScrollControlled: true,
      builder: (_) => _ProfileSheet(library.profile, library.ftp),
    );
    if (entered == null) return;
    final (profile, ftp) = entered;
    trainer.setRiderWeight(profile.weightKg);
    try {
      await settings.saveProfile(profile);
      await settings.writeFtp(ftp);
    } catch (error) {
      debugPrint('Saving the profile failed: $error');
    }
    await library.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final profile = library.profile;
        final known = [
          if (profile.weightKg != null) '${_kilos(profile.weightKg!)} kg',
          if (profile.age != null) '${profile.age} yr',
          if (profile.maxHeartRate != null) 'max ${profile.maxHeartRate}',
          if (library.ftp != null) 'FTP ${library.ftp}',
        ];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(
              known.isEmpty
                  ? 'Add your weight, age and FTP'
                  : known.join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _edit(context),
          ),
        );
      },
    );
  }
}

/// 75.0 reads as 75.
String _kilos(double weight) =>
    weight == weight.roundToDouble() ? '${weight.round()}' : '$weight';

/// The sex and four numbers, each of which may be left out. Closes with the profile and
/// the FTP, or with nothing when swiped away.
class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet(this.profile, this.ftp);

  final RiderProfile profile;
  final int? ftp;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late Sex? _sex = widget.profile.sex;
  late final _weight = _Entry(
    'Weight',
    'kg',
    30,
    200,
    widget.profile.weightKg == null ? '' : _kilos(widget.profile.weightKg!),
  );
  late final _age = _Entry('Age', 'years', 10, 100, widget.profile.age);
  late final _maxHeartRate = _Entry(
    'Max heart rate',
    'bpm',
    100,
    230,
    widget.profile.maxHeartRate,
  );
  late final _ftp = _Entry('FTP', 'W', 50, 600, widget.ftp);

  List<_Entry> get _entries => [_weight, _age, _maxHeartRate, _ftp];

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.text.dispose();
    }
    super.dispose();
  }

  void _save() {
    setState(() {
      for (final entry in _entries) {
        entry.check(whole: entry != _weight);
      }
    });
    if (_entries.any((entry) => entry.error != null)) return;
    Navigator.pop(context, (
      RiderProfile(
        sex: _sex,
        weightKg: _weight.value?.toDouble(),
        age: _age.value?.toInt(),
        maxHeartRate: _maxHeartRate.value?.toInt(),
      ),
      _ftp.value?.toInt(),
    ));
  }

  Widget _field(_Entry entry, {String? hint}) => Expanded(
    child: TextField(
      controller: entry.text,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      // Shows the estimate for the maximum heart rate as the age is typed.
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: entry.label,
        suffixText: entry.unit,
        hintText: hint,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        errorText: entry.error,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final age = int.tryParse(_age.text.text.trim());
    final estimate = RiderProfile(age: age).zoneMaxHeartRate;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text('Your profile', style: theme.textTheme.titleLarge),
            SexPicker(
              value: _sex,
              onChanged: (sex) => setState(() => _sex = sex),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [_field(_weight), _field(_age)],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                _field(
                  _maxHeartRate,
                  hint: estimate == null ? null : '≈ $estimate',
                ),
                _field(_ftp),
              ],
            ),
            Text(
              'Without a measured maximum heart rate, it is estimated from '
              'your age. All of this stays on your phone.',
              style: theme.textTheme.bodySmall,
            ),
            SizedBox(
              height: 52,
              child: FilledButton(onPressed: _save, child: const Text('Save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// One number on the panel, and what is wrong with it.
class _Entry {
  _Entry(this.label, this.unit, this.min, this.max, Object? current)
    : text = TextEditingController(text: '${current ?? ''}');

  final String label;
  final String unit;
  final int min;
  final int max;
  final TextEditingController text;

  /// Null when empty or wrong.
  num? value;
  String? error;

  void check({required bool whole}) {
    // Many keyboards offer a comma for decimals.
    final typed = text.text.trim().replaceAll(',', '.');
    final number = whole ? int.tryParse(typed) : double.tryParse(typed);
    final valid = number != null && number >= min && number <= max;
    value = valid ? number : null;
    error = typed.isEmpty || valid ? null : '$min to $max';
  }
}
