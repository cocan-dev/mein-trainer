import 'dart:typed_data';

/// Hands a finished file to the rest of the phone.
abstract interface class RideExporter {
  /// Lets the rider choose where to put it. False when they backed out.
  Future<bool> save(String fileName, Uint8List bytes);

  /// Offers it to other apps.
  Future<void> share(String fileName, Uint8List bytes);
}
