import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'ride_exporter.dart';

class PhoneRideExporter implements RideExporter {
  static const _mimeType = 'application/octet-stream';

  @override
  Future<bool> save(String fileName, Uint8List bytes) async =>
      await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: _mimeType,
      ) !=
      null;

  @override
  Future<void> share(String fileName, Uint8List bytes) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: _mimeType)],
        fileNameOverrides: [fileName],
      ),
    );
  }
}
