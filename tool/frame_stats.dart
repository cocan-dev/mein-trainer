import 'dart:typed_data';

/// How long frames took: the average, the slow end and how many were late.
class FrameStats {
  /// One count per tenth of a millisecond, up to 100 ms.
  final _build = Int32List(1001);
  final _raster = Int32List(1001);
  var _buildSum = 0.0;
  var _rasterSum = 0.0;

  int frames = 0;

  /// Frames that missed the screen's next refresh.
  int late = 0;

  void add(Duration build, Duration raster, {required double budget}) {
    final b = build.inMicroseconds / 1000;
    final r = raster.inMicroseconds / 1000;
    frames++;
    _buildSum += b;
    _rasterSum += r;
    _build[(b * 10).round().clamp(0, 1000)]++;
    _raster[(r * 10).round().clamp(0, 1000)]++;
    // Both happen side by side, so either one alone can make a frame late.
    if (b > budget || r > budget) late++;
  }

  double get build => frames == 0 ? 0 : _buildSum / frames;
  double get raster => frames == 0 ? 0 : _rasterSum / frames;

  /// The time that 99 in 100 frames stayed within.
  double get buildSlow => _slow(_build);
  double get rasterSlow => _slow(_raster);

  double get latePercent => frames == 0 ? 0 : late * 100 / frames;

  double _slow(Int32List counts) {
    final wanted = (frames * 0.99).ceil();
    var seen = 0;
    for (var i = 0; i < counts.length; i++) {
      seen += counts[i];
      if (seen >= wanted) return i / 10;
    }
    return 100;
  }
}
