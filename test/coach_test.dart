import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ui/coach.dart';

void main() {
  const standing = RideState(running: true, pedaling: false);
  const riding = RideState(running: true, pedaling: true, kmh: 28);

  /// Runs [state] for [seconds] in steps of a quarter second, and gives every
  /// cheer that came up, with the second it came.
  List<(double, Cheer)> run(
    Coach coach,
    RideState state,
    double seconds, {
    double from = 0,
  }) {
    final heard = <(double, Cheer)>[];
    Cheer? last;
    for (var t = 0.25; t <= seconds; t += 0.25) {
      final now = coach.follow(state, 0.25);
      if (now != null && now != last) heard.add((from + t, now));
      last = now;
    }
    return heard;
  }

  test('a rider who starts but does not pedal gets a nudge after a while', () {
    final heard = run(Coach(random: Random(1)), standing, 40);
    expect(heard, isNotEmpty);
    expect(heard.first.$1, inInclusiveRange(5, 5.5));
    expect(heard.first.$2.text, isNotEmpty);
    // Then every twelve seconds, as long as the legs stand still.
    expect(heard.length, inInclusiveRange(3, 4));
    for (var i = 1; i < heard.length; i++) {
      expect(heard[i].$1 - heard[i - 1].$1, greaterThanOrEqualTo(Coach.gap));
    }
  });

  test('nothing is said to a rider who pedals along', () {
    expect(run(Coach(), riding, 40), isEmpty);
  });

  test('a cheer stays a few seconds and then goes', () {
    final coach = Coach(random: Random(2));
    run(coach, standing, 5.25);
    expect(coach.follow(standing, 0.25), isNotNull);
    var gone = 0.0;
    while (coach.follow(standing, 0.25) != null) {
      gone += 0.25;
    }
    expect(gone, inInclusiveRange(3, 4.5));
  });

  test('after pedaling and stopping, the words are about not stopping', () {
    final coach = Coach(random: Random(3));
    run(coach, riding, 10);
    final heard = run(coach, standing, 10, from: 10);
    expect(heard, isNotEmpty);
    // Quicker than at the start.
    expect(heard.first.$1 - 10, inInclusiveRange(4, 4.5));
  });

  test('nothing is said over a pause', () {
    const paused = RideState(running: false, pedaling: false);
    expect(run(Coach(), paused, 60), isEmpty);
  });

  test('the same words or look never come twice in a row', () {
    final coach = Coach(random: Random(5));
    final heard = run(coach, standing, 3000);
    expect(heard.length, greaterThan(100));
    final styles = <CheerStyle>{};
    for (var i = 1; i < heard.length; i++) {
      expect(heard[i].$2.style, isNot(heard[i - 1].$2.style));
      expect(heard[i].$2.text, isNot(heard[i - 1].$2.text));
      styles.add(heard[i].$2.style);
    }
    expect(styles, CheerStyle.values.toSet(), reason: 'all three in use');
  });

  test('a long climb gets a cheer now and then', () {
    const climbing = RideState(
      running: true,
      pedaling: true,
      grade: 7,
      kmh: 14,
    );
    final heard = run(Coach(random: Random(6)), climbing, 200);
    expect(heard.first.$1, inInclusiveRange(45, 46));
    expect(heard.length, inInclusiveRange(3, 5));
  });

  test('the halfway mark and the last stretch are called once each', () {
    final coach = Coach(random: Random(7));
    run(coach, riding, 5);
    RideState at(double done, double left) => RideState(
      running: true,
      pedaling: true,
      kmh: 30,
      done: done,
      left: left,
    );
    final halfway = run(coach, at(0.5, 5000), 5);
    expect(halfway.single.$2.text, contains('Halfway'));
    expect(run(coach, at(0.55, 4500), 30), isEmpty, reason: 'only once');
    final near = run(coach, at(0.95, 480), 5);
    expect(near.single.$2.text, contains('500'));
    final last = run(coach, at(0.99, 90), 20);
    expect(last.single.$2.shout, 'Sprint!');
    expect(run(coach, at(0.995, 40), 40), isEmpty);
  });

  test('a short route does not end the ride before it starts', () {
    const short = RideState(running: true, pedaling: false, done: 0, left: 80);
    final heard = run(Coach(random: Random(8)), short, 20);
    for (final (_, cheer) in heard) {
      expect(cheer.shout, isNot('Sprint!'));
    }
  });

  test('a cheer goes to the TV and comes back the same', () {
    const cheer = Cheer(
      text: 'Steady now.',
      shout: 'Steady!',
      style: CheerStyle.shout,
    );
    expect(Cheer.fromJson(cheer.toJson()), cheer);
    expect(Cheer.fromJson(null), isNull);
    expect(Cheer.fromJson(['nonsense', 'a', 'b']), isNull);
  });
}
