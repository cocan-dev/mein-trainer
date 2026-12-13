/// A route from the side, coloured by how steep it is.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';
import 'effort.dart';

class RouteProfile extends CustomPainter {
  RouteProfile(this.track, {this.parts = 56});

  final RouteTrack track;
  final int parts;

  @override
  void paint(Canvas canvas, Size size) {
    final low = track.lowest;
    // Small differences in height must not look like mountains.
    final rise = max(200.0, track.highest - low);
    double y(double s) =>
        size.height - 5 - (track.elevation(s) - low) / rise * (size.height - 7);
    final piece = track.length / parts;
    for (var i = 0; i < parts; i++) {
      final from = i * piece, to = from + piece;
      final left = i * size.width / parts;
      final right = (i + 1) * size.width / parts + 0.5;
      canvas.drawPath(
        Path()..addPolygon([
          Offset(left, size.height),
          Offset(left, y(from)),
          Offset(right, y(to)),
          Offset(right, size.height),
        ], true),
        Paint()
          ..color = gradeColor(
            (track.elevation(to) - track.elevation(from)) / piece * 100,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(RouteProfile old) =>
      old.track != track || old.parts != parts;
}
