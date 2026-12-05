import 'dart:async';
import 'dart:math';

import '../domain/models.dart';
import '../domain/qr_code.dart';
import 'repositories.dart';

/// In-memory backend for tests and the no-Firebase demo mode.
/// It applies the same rules the Cloud Functions enforce.
class MemoryBackend implements AuthRepository, ClassRepository {
  MemoryBackend({DateTime Function()? clock, Random? random})
      : _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  final DateTime Function() _clock;
  final Random _random;

  final _users = <String, (AppUser, String)>{}; // uid -> (user, password)
  final _classes = <String, ClassRoom>{};
  final _sessions = <String, Session>{};
  final _secrets = <String, String>{};
  final _attendance = <String, Map<String, AttendanceRecord>>{}; // sessionId -> studentId -> record
  final _changes = StreamController<void>.broadcast();
  final _userChanges = StreamController<AppUser?>.broadcast();
  AppUser? _current;
  int _nextId = 1;

  String _id(String prefix) => '$prefix${_nextId++}';

  void _notify() => _changes.add(null);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  // --- auth ---------------------------------------------------------------

  @override
  AppUser? get current => _current;

  @override
  Stream<AppUser?> get user async* {
    yield _current;
    yield* _userChanges.stream;
  }

  @override
  Future<void> register({required String name, required String email, required String password, required Role role}) async {
    final normalized = email.trim().toLowerCase();
    if (_users.values.any((u) => u.$1.email == normalized)) {
      throw const AuthException('An account with this email already exists.');
    }
    if (password.length < 8) throw const AuthException('Use at least 8 characters for the password.');
    final user = AppUser(uid: _id('u'), name: name.trim(), email: normalized, role: role);
    _users[user.uid] = (user, password);
    _current = user;
    _userChanges.add(user);
  }

  @override
  Future<void> signIn(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    for (final (user, pw) in _users.values) {
      if (user.email == normalized && pw == password) {
        _current = user;
        _userChanges.add(user);
        return;
      }
    }
    throw const AuthException('Incorrect email or password.');
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _userChanges.add(null);
  }

  // --- classes ------------------------------------------------------------

  @override
  Stream<List<ClassRoom>> classesFor(AppUser user) => _watch(() => [
        for (final c in _classes.values)
          if (user.isTeacher ? c.teacherId == user.uid : c.studentIds.contains(user.uid)) c,
      ]);

  String _joinCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O or 1/I
    while (true) {
      final code = List.generate(6, (_) => alphabet[_random.nextInt(alphabet.length)]).join();
      if (_classes.values.every((c) => c.joinCode != code)) return code;
    }
  }

  @override
  Future<ClassRoom> createClass(AppUser teacher, {required String name, required String courseCode}) async {
    if (!teacher.isTeacher) throw const AuthException('Only teachers can create classes.');
    final c = ClassRoom(
      id: _id('c'),
      name: name.trim(),
      courseCode: courseCode.trim().toUpperCase(),
      teacherId: teacher.uid,
      teacherName: teacher.name,
      joinCode: _joinCode(),
      studentIds: const [],
    );
    _classes[c.id] = c;
    _notify();
    return c;
  }

  @override
  Future<ClassRoom> joinClass(AppUser student, String joinCode) async {
    final code = joinCode.trim().toUpperCase();
    final match = _classes.values.where((c) => c.joinCode == code).toList();
    if (match.isEmpty) throw const AuthException('No class has that code. Check it with your teacher.');
    final c = match.first;
    if (c.studentIds.contains(student.uid)) return c;
    final updated = ClassRoom(
      id: c.id,
      name: c.name,
      courseCode: c.courseCode,
      teacherId: c.teacherId,
      teacherName: c.teacherName,
      joinCode: c.joinCode,
      studentIds: [...c.studentIds, student.uid],
    );
    _classes[c.id] = updated;
    _notify();
    return updated;
  }

  // --- sessions -----------------------------------------------------------

  Session _withCount(Session s) => Session(
        id: s.id,
        classId: s.classId,
        startedAt: s.startedAt,
        open: s.open,
        attendeeCount: _attendance[s.id]?.length ?? 0,
      );

  @override
  Stream<List<Session>> sessions(String classId) => _watch(() {
        final list = [for (final s in _sessions.values) if (s.classId == classId) _withCount(s)];
        list.sort((a, b) => b.startedAt.compareTo(a.startedAt));
        return list;
      });

  @override
  Future<(Session, String)> startSession(ClassRoom classRoom) async {
    final session = Session(id: _id('s'), classId: classRoom.id, startedAt: _clock(), open: true);
    final secret = List.generate(32, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    _sessions[session.id] = session;
    _secrets[session.id] = secret;
    _notify();
    return (session, secret);
  }

  @override
  Future<void> closeSession(Session session) async {
    final s = _sessions[session.id];
    if (s == null) return;
    _sessions[s.id] = Session(id: s.id, classId: s.classId, startedAt: s.startedAt, open: false);
    _notify();
  }

  @override
  Stream<int> attendeeCount(Session session) => _watch(() => _attendance[session.id]?.length ?? 0);

  @override
  Future<List<AttendanceRecord>> attendance(String classId) async => [
        for (final s in _sessions.values)
          if (s.classId == classId) ...?_attendance[s.id]?.values,
      ];

  @override
  Future<CheckInResult> checkIn(AppUser student, String scannedPayload) async {
    final scanned = CheckInCode.parse(scannedPayload);
    if (scanned == null) return const CheckInResult.failure('That QR code is not a class check-in code.');
    final session = _sessions[scanned.sessionId];
    final classRoom = _classes[scanned.classId];
    if (session == null || classRoom == null || session.classId != classRoom.id) {
      return const CheckInResult.failure('This session does not exist.');
    }
    if (!session.open) return const CheckInResult.failure('Your teacher has closed this session.');
    if (!classRoom.studentIds.contains(student.uid)) {
      return const CheckInResult.failure('You are not enrolled in this class. Join it with the class code first.');
    }
    if (!CheckInCode.verify(_secrets[session.id]!, scanned, _clock())) {
      return const CheckInResult.failure('This code has expired. Scan the code on the screen again.');
    }
    final records = _attendance.putIfAbsent(session.id, () => {});
    records.putIfAbsent(
      student.uid,
      () => AttendanceRecord(sessionId: session.id, studentId: student.uid, studentName: student.name, at: _clock()),
    );
    _notify();
    return CheckInResult.success(classRoom.name);
  }

  /// Fills the demo with a teacher, students, a class and a few past sessions.
  Future<void> seedDemo() async {
    await register(name: 'Dr. Ayesha Khan', email: 'teacher@demo.app', password: 'demo1234', role: Role.teacher);
    final teacher = current!;
    final c = await createClass(teacher, name: 'Computer Networks', courseCode: 'IT-306');
    final students = <AppUser>[];
    for (final name in ['Ali Raza', 'Sara Ahmed', 'Hamza Iqbal', 'Fatima Noor']) {
      await register(name: name, email: '${name.split(' ').first.toLowerCase()}@demo.app', password: 'demo1234', role: Role.student);
      students.add(current!);
      await joinClass(current!, c.joinCode);
    }
    final now = _clock();
    for (var week = 8; week >= 1; week--) {
      final s = Session(id: _id('s'), classId: c.id, startedAt: now.subtract(Duration(days: week * 7)), open: false);
      _sessions[s.id] = s;
      _secrets[s.id] = 'past';
      for (var i = 0; i < students.length; i++) {
        // Hamza misses every other class so the 75% warning shows up
        if (i == 2 && week.isEven) continue;
        _attendance.putIfAbsent(s.id, () => {})[students[i].uid] =
            AttendanceRecord(sessionId: s.id, studentId: students[i].uid, studentName: students[i].name, at: s.startedAt);
      }
    }
    await signOut();
    _notify();
  }

  void dispose() {
    _changes.close();
    _userChanges.close();
  }
}
