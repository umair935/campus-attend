import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Rotating check-in codes.
///
/// The teacher's screen shows a QR code for the current 15-second step. The
/// code is an HMAC of the session id and step, keyed with a secret only the
/// teacher and the server know, so a forwarded screenshot stops working within
/// seconds. The Cloud Function in functions/src/codes.ts uses the same scheme.
class CheckInCode {
  CheckInCode._();

  static const stepSeconds = 15;
  static const prefix = 'campusattend';
  static const version = '1';

  static int stepAt(DateTime time) => time.toUtc().millisecondsSinceEpoch ~/ 1000 ~/ stepSeconds;

  /// Seconds until the code changes, for the countdown ring on the teacher's screen.
  static int secondsLeft(DateTime time) => stepSeconds - (time.toUtc().millisecondsSinceEpoch ~/ 1000) % stepSeconds;

  static String code(String secret, String sessionId, int step) {
    final mac = Hmac(sha256, utf8.encode(secret)).convert(utf8.encode('$sessionId:$step'));
    return mac.toString().substring(0, 8);
  }

  static String payload({required String secret, required String classId, required String sessionId, required DateTime at}) {
    final step = stepAt(at);
    return [prefix, version, classId, sessionId, '$step', code(secret, sessionId, step)].join(':');
  }

  /// Returns null if [raw] is not a check-in code from this app.
  static ScannedCode? parse(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length != 6 || parts[0] != prefix || parts[1] != version) return null;
    final step = int.tryParse(parts[4]);
    if (step == null || parts[2].isEmpty || parts[3].isEmpty || !RegExp(r'^[0-9a-f]{8}$').hasMatch(parts[5])) {
      return null;
    }
    return ScannedCode(classId: parts[2], sessionId: parts[3], step: step, code: parts[5]);
  }

  /// Server-side style check, also used by the in-memory demo backend.
  static bool verify(String secret, ScannedCode scanned, DateTime now) {
    final current = stepAt(now);
    if (scanned.step != current && scanned.step != current - 1) return false;
    return code(secret, scanned.sessionId, scanned.step) == scanned.code;
  }
}

class ScannedCode {
  const ScannedCode({required this.classId, required this.sessionId, required this.step, required this.code});

  final String classId;
  final String sessionId;
  final int step;
  final String code;
}
