/// Attendance arithmetic, including the 75% rule most universities in Pakistan use.
class AttendanceStats {
  const AttendanceStats({required this.attended, required this.total, this.required = 0.75});

  final int attended;
  final int total;

  /// Minimum share of classes a student must attend, 0.75 for 75%.
  final double required;

  double get percentage => total == 0 ? 100 : attended / total * 100;

  bool get isShort => total > 0 && attended / total < required;

  /// Classes that can still be missed while staying at or above the requirement.
  int get canMiss {
    if (isShort) return 0;
    // largest k with attended / (total + k) >= required
    final k = (attended / required - total + 1e-9).floor();
    return k < 0 ? 0 : k;
  }

  /// Classes in a row the student must attend to get back to the requirement.
  int get mustAttend {
    if (!isShort) return 0;
    // smallest n with (attended + n) / (total + n) >= required
    final n = ((required * total - attended) / (1 - required) - 1e-9).ceil();
    return n < 0 ? 0 : n;
  }

  String get advice {
    if (total == 0) return 'No classes held yet.';
    if (isShort) {
      return 'Below ${(required * 100).round()}%. Attend the next $mustAttend ${mustAttend == 1 ? 'class' : 'classes'} to recover.';
    }
    if (canMiss == 0) return 'Exactly at the limit. Missing the next class drops you below ${(required * 100).round()}%.';
    return 'You can miss $canMiss more ${canMiss == 1 ? 'class' : 'classes'} and stay above ${(required * 100).round()}%.';
  }
}
