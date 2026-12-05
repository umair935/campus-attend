import 'package:campus_attend/src/domain/attendance_stats.dart';
import 'package:campus_attend/src/domain/qr_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CheckInCode', () {
    test('matches the vector shared with the Cloud Function tests', () {
      expect(CheckInCode.code('test-secret', 'session-42', 123456), 'bfac1e1e');
      expect(CheckInCode.code('test-secret', 'session-42', 123457), 'b5efaf2a');
    });

    test('payload round trip', () {
      final at = DateTime.utc(2026, 12, 5, 10, 0, 7);
      final payload = CheckInCode.payload(secret: 's3cret', classId: 'c1', sessionId: 's1', at: at);
      final scanned = CheckInCode.parse(payload)!;
      expect(scanned.classId, 'c1');
      expect(scanned.sessionId, 's1');
      expect(scanned.step, CheckInCode.stepAt(at));
      expect(CheckInCode.verify('s3cret', scanned, at), isTrue);
    });

    test('a code stays valid for one extra step, then expires', () {
      final at = DateTime.utc(2026, 12, 5, 10, 0, 0);
      final scanned = CheckInCode.parse(CheckInCode.payload(secret: 'k', classId: 'c', sessionId: 's', at: at))!;
      expect(CheckInCode.verify('k', scanned, at.add(const Duration(seconds: 15))), isTrue);
      expect(CheckInCode.verify('k', scanned, at.add(const Duration(seconds: 30))), isFalse);
      expect(CheckInCode.verify('other-secret', scanned, at), isFalse);
    });

    test('rejects other QR codes', () {
      expect(CheckInCode.parse('https://example.com'), isNull);
      expect(CheckInCode.parse('campusattend:1:c:s:notanumber:abcdef12'), isNull);
      expect(CheckInCode.parse('campusattend:2:c:s:1:abcdef12'), isNull);
      expect(CheckInCode.parse('campusattend:1:c:s:1:XYZ'), isNull);
    });

    test('countdown', () {
      expect(CheckInCode.secondsLeft(DateTime.utc(2026, 1, 1, 0, 0, 0)), 15);
      expect(CheckInCode.secondsLeft(DateTime.utc(2026, 1, 1, 0, 0, 14)), 1);
    });
  });

  group('AttendanceStats and the 75% rule', () {
    test('can still miss classes', () {
      const s = AttendanceStats(attended: 9, total: 10);
      expect(s.percentage, 90);
      expect(s.canMiss, 2);
      expect(s.advice, 'You can miss 2 more classes and stay above 75%.');
    });

    test('exactly at the limit', () {
      const s = AttendanceStats(attended: 3, total: 4);
      expect(s.isShort, isFalse);
      expect(s.canMiss, 0);
      expect(s.advice, startsWith('Exactly at the limit'));
    });

    test('short of attendance', () {
      const s = AttendanceStats(attended: 7, total: 10);
      expect(s.isShort, isTrue);
      expect(s.mustAttend, 2);
      expect(const AttendanceStats(attended: 5, total: 10).mustAttend, 10);
      expect(s.advice, 'Below 75%. Attend the next 2 classes to recover.');
    });

    test('no classes yet', () {
      const s = AttendanceStats(attended: 0, total: 0);
      expect(s.percentage, 100);
      expect(s.advice, 'No classes held yet.');
    });
  });
}
