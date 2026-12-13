/// Letting the rider choose a GPX file.
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// A file the rider picked.
typedef PickedFile = ({String name, Uint8List bytes});

/// Asks for a file; null when the rider backed out.
typedef PickRoute = Future<PickedFile?> Function();

/// Android knows no type for .gpx, so any file can be picked; reading it tells
/// whether it is one.
Future<PickedFile?> pickGpxFile() async {
  final file = await FilePicker.pickFile();
  if (file == null) return null;
  return (name: file.name, bytes: await file.readAsBytes());
}
