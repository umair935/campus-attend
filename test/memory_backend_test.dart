import 'package:campus_attend/src/data/memory_backend.dart';
import 'package:campus_attend/src/data/repositories.dart';
import 'package:campus_attend/src/domain/models.dart';
import 'package:campus_attend/src/domain/qr_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late MemoryBackend backend;
  late AppUser teacher;
  late AppUser student;
  late AppUser outsider;

  setUp(() async {
    now = DateTime.utc(2026, 12, 5, 9, 0, 0);
    backend = MemoryBackend(clock: () => now);
    await backend.register(name: 'Dr. Khan', email: 't@uni.edu', password: 'password1', role: Role.teacher);
    teacher = backend.current!;
    await backend.register(name: 'Ali', email: 'ali@uni.edu', password: 'password1', role: Role.student);
    student = backend.current!;
    await backend.register(name: 'Zara', email: 'zara@uni.edu', password: 'password1', role: Role.student);
    outsider = backend.current!;
  });

  tearDown(() => backend.dispose());

  Future<(ClassRoom, Session, String)> openSession() async {
    final c = await backend.createClass(teacher, name: 'Networks', courseCode: 'it-306');
    final joined = await backend.joinClass(student, c.joinCode.toLowerCase());
    final (session, secret) = await backend.startSession(joined);
    return (joined, session, secret);
  }

  test('auth errors', () async {
    expect(() => backend.signIn('ali@uni.edu', 'wrong'), throwsA(isA<AuthException>()));
    expect(
      () => backend.register(name: 'X', email: 'ALI@uni.edu', password: 'password1', role: Role.student),
      throwsA(isA<AuthException>()),
    );
  });

  test('students only see classes they joined', () async {
    final (c, _, _) = await openSession();
    expect(c.courseCode, 'IT-306');
    expect(await backend.classesFor(student).first, hasLength(1));
    expect(await backend.classesFor(outsider).first, isEmpty);
    expect(() => backend.joinClass(student, 'NOPE00'), throwsA(isA<AuthException>()));
  });

  test('check-in with a fresh code', () async {
    final (c, s, secret) = await openSession();
    final payload = CheckInCode.payload(secret: secret, classId: c.id, sessionId: s.id, at: now);
    final result = await backend.checkIn(student, payload);
    expect(result.ok, isTrue);
    expect(result.className, 'Networks');
    expect(await backend.attendeeCount(s).first, 1);
    // scanning twice does not count twice
    await backend.checkIn(student, payload);
    expect(await backend.attendance(c.id), hasLength(1));
  });

  test('a forwarded code expires', () async {
    final (c, s, secret) = await openSession();
    final payload = CheckInCode.payload(secret: secret, classId: c.id, sessionId: s.id, at: now);
    now = now.add(const Duration(seconds: 45));
    final result = await backend.checkIn(student, payload);
    expect(result.ok, isFalse);
    expect(result.error, contains('expired'));
  });

  test('outsiders and closed sessions are refused', () async {
    final (c, s, secret) = await openSession();
    final payload = CheckInCode.payload(secret: secret, classId: c.id, sessionId: s.id, at: now);
    expect((await backend.checkIn(outsider, payload)).error, contains('not enrolled'));
    await backend.closeSession(s);
    expect((await backend.checkIn(student, payload)).error, contains('closed'));
    expect((await backend.checkIn(student, 'hello')).error, contains('not a class check-in code'));
  });

  test('demo seed has a student below 75%', () async {
    final demo = MemoryBackend();
    await demo.seedDemo();
    await demo.signIn('hamza@demo.app', 'demo1234');
    final hamza = demo.current!;
    final classes = await demo.classesFor(hamza).first;
    final records = await demo.attendance(classes.single.id);
    expect(records.where((r) => r.studentId == hamza.uid), hasLength(4));
    demo.dispose();
  });
}
