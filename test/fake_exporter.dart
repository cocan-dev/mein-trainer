import 'dart:typed_data';

import 'package:mein_trainer/rides/ride_exporter.dart';

class FakeExporter implements RideExporter {
  final saved = <String>[];
  final shared = <String>[];

  /// What was saved, by file name.
  final files = <String, Uint8List>{};

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved.add(fileName);
    files[fileName] = bytes;
    return true;
  }

  @override
  Future<void> share(String fileName, Uint8List bytes) async =>
      shared.add(fileName);
}
