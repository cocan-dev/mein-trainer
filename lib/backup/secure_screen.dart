/// What the phone can do to keep a secret on screen from leaking: hide the
/// screen from screenshots and from the recent apps list, and copy text so
/// that Android hides it from other apps.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract interface class SecureScreen {
  /// While on, the screen cannot be captured.
  Future<void> hide(bool on);

  /// Copies [text] and marks the copy as sensitive.
  Future<void> copySecret(String text);
}

/// Where there is no such thing, as in a test or a browser: a plain copy.
class PlainScreen implements SecureScreen {
  const PlainScreen();

  @override
  Future<void> hide(bool on) async {}

  @override
  Future<void> copySecret(String text) =>
      Clipboard.setData(ClipboardData(text: text));
}

/// Asks the Android side of the app, which sets the flags.
class PhoneSecureScreen implements SecureScreen {
  const PhoneSecureScreen();

  static const _phone = MethodChannel('dev.cocan.meintrainer/phone');

  @override
  Future<void> hide(bool on) async {
    try {
      await _phone.invokeMethod<void>('secure', {'on': on});
    } on MissingPluginException {
      // Not on a phone that has it: nothing to hide from.
    } catch (error) {
      debugPrint('Hiding the screen failed: $error');
    }
  }

  @override
  Future<void> copySecret(String text) async {
    try {
      await _phone.invokeMethod<void>('copySecret', {'text': text});
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: text));
    }
  }
}
