import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/race.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';

/// A flat road, [km] long, dead straight unless [headings] say otherwise.
RouteTrack road({int km = 20, List<double>? headings}) {
  final points = headings?.length ?? km * 10 + 1;
  return RouteTrack(
    spacing: 100,
    elevations: List.filled(points, 0),
    headings: headings ?? List.filled(points, 0),
  );
}

void main() {
  /// Somebody at [at] metres who does not move on their own.
  Rival still(String name, double at) => Rival(name, 'm-classic', 0, 0, at);

  Race race(
    List<Rival> rivals, {
    RaceRules rules = RaceRules.half,
    List<double>? boxes,
    RouteTrack? track,
  }) => Race(track ?? road(), rules, rivals: rivals, boxes: boxes);

  /// Holds the rider [gap] metres behind [rival] for [seconds].
  void sit(Race race, Rival rival, double gap, int seconds) {
    for (var i = 0; i < seconds; i++) {
      final to = rival.distance - gap;
      race.advance(to - race.distance, 1);
    }
  }

  // A rival without power still rolls at the slowest speed there is, so the
  // tests hold their gap to it rather than a place on the road.

  test('farther back than twelve metres is not drafting', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 14, 60);

    expect(r.draft, isNull);
    expect(r.cards, isEmpty);
  });

  test('inside twelve metres the clock runs down from 25 seconds', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 8, 10);

    expect(r.draft!.rival, lea);
    expect(r.draft!.left, closeTo(15, 1.01));
    expect(r.draft!.passedYou, isFalse);
  });

  test('staying longer than 25 seconds is a card', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 8, 24);
    expect(r.cards, isEmpty);
    sit(r, lea, 8, 2);

    expect(r.cards.single.behind, 'Lea');
    expect(r.owed, const Duration(minutes: 2));
  });

  test('passing in time costs nothing', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 8, 20);
    final news = r.advance(lea.distance + 5 - r.distance, 1);

    expect(news, 'You passed Lea!');
    expect(r.draft, isNull);
    expect(r.cards, isEmpty);
  });

  test('dipping out for a moment does not reset the clock', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 8, 20);
    r.advance(0, 0.1);
    lea.distance += 6;
    r.advance(0, 2);
    expect(r.draft, isNull);
    sit(r, lea, 8, 8);

    expect(r.cards, hasLength(1));
  });

  test('time well clear of the zone is won back', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 8, 20);
    // Lea gets away for a minute.
    lea.distance += 100;
    r.advance(0, 60);
    sit(r, lea, 8, 20);

    expect(r.cards, isEmpty);
  });

  test('somebody who comes past has to be let go', () {
    final tom = still('Tom', 500);
    final r = race([tom]);
    r.advance(505, 1);
    expect(r.draft, isNull);

    tom.distance = r.distance + 2;
    r.advance(0, 1);

    expect(r.passedBy, tom);
    expect(r.draft!.passedYou, isTrue);
  });

  test('riders who are level do not pass each other back and forth', () {
    final tom = still('Tom', 500);
    final r = race([tom]);
    r.advance(tom.distance - 5, 1);

    final news = <String>[];
    for (var i = 0; i < 20; i++) {
      final to = tom.distance + (i.isEven ? 0.8 : -0.8);
      final said = r.advance(to - r.distance, 0.01);
      if (said != null) news.add(said);
    }

    expect(news, isEmpty);
    expect(r.timesPassed, 0);
  });

  test('the edge of a zone is not in and out', () {
    final lea = still('Lea', 500);
    final r = race([lea]);

    sit(r, lea, 12.6, 5);
    expect(r.draft, isNull);
    sit(r, lea, 11, 2);
    lea.distance = r.distance + 12.6;
    r.advance(0, 0.1);
    expect(r.draft, isNotNull);
    lea.distance = r.distance + 13.5;
    r.advance(0, 0.1);
    expect(r.draft, isNull);
  });

  test('the clock stops in a sharp bend', () {
    // Turning half a right angle every hundred metres.
    final winding = road(headings: [for (var i = 0; i < 200; i++) i * 3.0]);
    final lea = still('Lea', 500);
    final r = race([lea], track: winding);

    sit(r, lea, 8, 60);

    expect(r.draft!.clockStopped, isTrue);
    expect(r.cards, isEmpty);
  });

  test('the time is sat out at the next box', () {
    final lea = still('Lea', 500);
    final r = race([lea], rules: RaceRules.sprint, boxes: [2000]);
    sit(r, lea, 8, 26);
    expect(r.nextBox, 2000);

    r.advance(5000, 1);
    expect(r.distance, 2000);
    expect(r.serving, 30);

    r.advance(40, 10);
    expect(r.distance, 2000, reason: 'soft pedaling goes nowhere');
    expect(r.serving, closeTo(20, 0.001));

    r.advance(0, 25);
    expect(r.serving, isNull);
    expect(r.owed, Duration.zero);
    r.advance(100, 5);
    expect(r.distance, 2100);
  });

  test('riders who go by during the stop are counted', () {
    final lea = still('Lea', 500);
    final fast = Rival('Max', 'm-classic', 0, 400, 1000);
    final r = race([lea, fast], rules: RaceRules.sprint, boxes: [2000]);
    sit(r, lea, 8, 26);
    fast.distance = 1900;
    r.advance(5000, 1);

    r.advance(0, 25);

    expect(r.gonePast, 1);
  });

  test('staying on after a card is not a second card', () {
    final lea = still('Lea', 500);
    final r = race([lea], rules: RaceRules.olympic);

    sit(r, lea, 8, 120);

    expect(r.cards, hasLength(1));
    expect(r.draft!.carded, isTrue);
  });

  test('the last card allowed puts the rider out', () {
    final lea = still('Lea', 500);
    final r = race([lea], rules: RaceRules.olympic);

    sit(r, lea, 8, 26);
    expect(r.out, isFalse);
    // Lea gets clear, and is caught again.
    lea.distance += 100;
    r.advance(0, 1);
    sit(r, lea, 8, 27);

    expect(r.out, isTrue);
    expect(r.draft, isNull);
    expect(r.nextBox, isNull);
  });

  test('time that cannot be sat out goes on at the end', () {
    final lea = still('Lea', 500);
    final r = race([lea], rules: RaceRules.sprint, boxes: []);
    sit(r, lea, 8, 26);

    r.advance(30000, 100);

    expect(r.finished, isTrue);
    expect(r.raceTime, r.time + 30);
    expect(r.ridingTime, r.time);
  });

  test('a penalty costs places', () {
    // Comes in roughly a minute after the rider.
    final ben = Rival('Ben', 'm-classic', 0, 143, 19000);
    final r = race([ben]);
    r.advance(20000, 60);

    expect(r.placeWith(r.time), 1);
    expect(r.placeWith(r.time + 120), 2);
  });

  test('the field has riders to catch and riders to come', () {
    final field = raceField(ftp: 220);

    expect(field, hasLength(23));
    expect(field.map((r) => r.name).toSet(), hasLength(23));
    expect(field.where((r) => r.distance > 0), hasLength(14));
    final slowest = field.first.watts;
    expect(field.last.watts, greaterThan(slowest));
  });

  test('there is always a box before the line', () {
    expect(Race.boxesFor(road(km: 21)), [5000, 10000, 15000, 20000, 20700]);
    expect(Race.boxesFor(road(km: 3)), [2700]);
  });
}
