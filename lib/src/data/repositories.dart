import '../domain/models.dart';

/// What the UI needs from the backend. Firebase implements it in production;
/// the in-memory version powers tests and the demo mode.
abstract class AuthRepository {
  Stream<AppUser?> get user;
  AppUser? get current;
  Future<void> signIn(String email, String password);
  Future<void> register({required String name, required String email, required String password, required Role role});
  Future<void> signOut();
}

abstract class ClassRepository {
  Stream<List<ClassRoom>> classesFor(AppUser user);
  Future<ClassRoom> createClass(AppUser teacher, {required String name, required String courseCode});

  /// Students join with the six-character code the teacher shares.
  Future<ClassRoom> joinClass(AppUser student, String joinCode);

  Stream<List<Session>> sessions(String classId);

  /// Opens a session and returns it with the secret used for rotating codes.
  Future<(Session, String)> startSession(ClassRoom classRoom);
  Future<void> closeSession(Session session);
  Stream<int> attendeeCount(Session session);

  Future<List<AttendanceRecord>> attendance(String classId);
  Future<CheckInResult> checkIn(AppUser student, String scannedPayload);
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}
