import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ui/format.dart';

void main() {
  final now = DateTime(2026, 12, 12, 9);

  test('names days the way people do', () {
    expect(formatDay(DateTime(2026, 12, 12, 0, 1), now), 'Today');
    expect(formatDay(DateTime(2026, 12, 11, 23, 59), now), 'Yesterday');
    expect(formatDay(DateTime(2026, 12, 9, 18), now), 'Wed 9 Dec');
    expect(formatDay(DateTime(2025, 12, 9, 18), now), 'Tue 9 Dec 2025');
    expect(formatMonth(DateTime(2025, 1, 5), now), 'January 2025');
  });

  test('adds up hours and minutes', () {
    expect(formatTotal(const Duration(minutes: 45, seconds: 59)), '45 min');
    expect(formatTotal(const Duration(hours: 6, minutes: 12)), '6 h 12 min');
  });
}
