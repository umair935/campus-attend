/// Plain data classes shared by the UI, the repositories and the tests.
library;

enum Role { teacher, student }

class AppUser {
  const AppUser({required this.uid, required this.name, required this.email, required this.role});

  final String uid;
  final String name;
  final String email;
  final Role role;

  bool get isTeacher => role == Role.teacher;
}

class ClassRoom {
  const ClassRoom({
    required this.id,
    required this.name,
    required this.courseCode,
    required this.teacherId,
    required this.teacherName,
    required this.joinCode,
    required this.studentIds,
  });

  final String id;
  final String name;

  /// For example CS-301.
  final String courseCode;
  final String teacherId;
  final String teacherName;

  /// Six characters students type to join.
  final String joinCode;
  final List<String> studentIds;
}

class Session {
  const Session({
    required this.id,
    required this.classId,
    required this.startedAt,
    required this.open,
    this.attendeeCount = 0,
  });

  final String id;
  final String classId;
  final DateTime startedAt;
  final bool open;
  final int attendeeCount;
}

class AttendanceRecord {
  const AttendanceRecord({required this.sessionId, required this.studentId, required this.studentName, required this.at});

  final String sessionId;
  final String studentId;
  final String studentName;
  final DateTime at;
}

class CheckInResult {
  const CheckInResult.success(this.className) : error = null;
  const CheckInResult.failure(String this.error) : className = null;

  final String? className;
  final String? error;

  bool get ok => error == null;
}
