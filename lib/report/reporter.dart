/// Telling the people who make the app that something is wrong: an email the
/// rider reads and sends themselves. There is no server.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Where reports go: `--dart-define=REPORT_EMAIL=...`. Without it the email
/// opens with no address filled in.
const reportAddress = String.fromEnvironment('REPORT_EMAIL');

/// What a report says about the phone and the app.
typedef AppInfo = ({String phone, String version});

abstract interface class Reporter {
  Future<AppInfo> about();

  /// Opens the rider's email app with this written already. False when there
  /// is no app to open.
  Future<bool> email({
    required String to,
    required String subject,
    required String body,
  });
}

/// Asks Android, through the app's own few lines of Kotlin.
class PhoneReporter implements Reporter {
  const PhoneReporter();

  static const _phone = MethodChannel('dev.cocan.meintrainer/phone');

  @override
  Future<AppInfo> about() async {
    final said = await _phone.invokeMapMethod<String, String>('about');
    return (phone: said?['phone'] ?? '', version: said?['version'] ?? '');
  }

  @override
  Future<bool> email({
    required String to,
    required String subject,
    required String body,
  }) async =>
      await _phone.invokeMethod<bool>('email', {
        'to': to,
        'subject': subject,
        'body': body,
      }) ??
      false;
}

/// Hands the reporter down to whatever offers a report. Without one, nothing
/// about reporting is shown.
class ReportScope extends InheritedWidget {
  const ReportScope({super.key, required this.reporter, required super.child});

  final Reporter? reporter;

  static Reporter? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReportScope>()?.reporter;

  @override
  bool updateShouldNotify(ReportScope old) => reporter != old.reporter;
}
