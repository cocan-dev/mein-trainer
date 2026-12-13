import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ui/riding_pose.dart';
import 'package:mein_trainer/ui/rider_art.dart';

void main() {
  Pose fit({
    int watts = 180,
    int? rpm = 85,
    double kmh = 25,
    double grade = 0,
    int? ftp = 200,
  }) => poseFor(watts: watts, rpm: rpm, kmh: kmh, grade: grade, ftp: ftp);

  test('the movement follows what the rider does', () {
    expect(fit(), Pose.rolling);
    expect(fit(grade: 7), Pose.climbing);
    expect(fit(grade: 7, rpm: 58), Pose.standing, reason: 'slow legs');
    expect(fit(grade: 7, watts: 230), Pose.standing, reason: 'a hard push');
    expect(fit(watts: 320), Pose.sprinting);
    expect(fit(watts: 0, rpm: 0, kmh: 42), Pose.tucked);
    expect(fit(watts: 0, rpm: 0, kmh: 0), Pose.rolling, reason: 'standing by');
  });

  test('a steep road alone does not make the rider stand up', () {
    expect(fit(grade: 14), Pose.climbing);
  });

  test('without a leg speed from the trainer, power decides', () {
    expect(fit(rpm: null, grade: 7), Pose.climbing);
    expect(fit(rpm: null, watts: 0, kmh: 42), Pose.tucked);
  });

  test('an unknown threshold power is guessed', () {
    expect(fit(watts: 250, ftp: null), Pose.rolling);
    expect(fit(watts: 300, ftp: null), Pose.sprinting);
  });

  test('the movement only changes once the new one lasts', () {
    final hold = PoseHold();
    expect(hold.follow(Pose.climbing, 1), Pose.rolling);
    expect(hold.follow(Pose.rolling, 1), Pose.rolling);
    expect(hold.follow(Pose.climbing, 1), Pose.rolling, reason: 'anew');
    expect(hold.follow(Pose.climbing, 0.6), Pose.climbing);
    expect(hold.follow(Pose.sprinting, 0.4), Pose.sprinting);
    expect(hold.follow(Pose.tucked, 0), Pose.tucked);
  });
}
