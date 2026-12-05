import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/models.dart';
import 'repositories.dart';

/// Firestore layout:
///   users/{uid}                                  name, email, role
///   classes/{classId}                            name, courseCode, teacherId, teacherName, joinCode, studentIds
///   classes/{classId}/sessions/{sessionId}       startedAt, open, attendeeCount
///   classes/{classId}/sessions/{id}/attendance/{uid}   studentName, at      (written only by the checkIn function)
///   sessionSecrets/{sessionId}                   secret, classId, teacherId (readable only by the teacher)
class FirebaseBackend implements AuthRepository, ClassRepository {
  FirebaseBackend({FirebaseAuth? auth, FirebaseFirestore? db, FirebaseFunctions? functions})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  AppUser? _current;

  CollectionReference<Map<String, dynamic>> get _classes => _db.collection('classes');

  // --- auth ---------------------------------------------------------------

  @override
  AppUser? get current => _current;

  @override
  Stream<AppUser?> get user => _auth.authStateChanges().asyncMap((u) async {
        if (u == null) return _current = null;
        final doc = await _db.collection('users').doc(u.uid).get();
        final data = doc.data();
        if (data == null) return _current = null;
        return _current = AppUser(
          uid: u.uid,
          name: data['name'] as String? ?? '',
          email: data['email'] as String? ?? u.email ?? '',
          role: data['role'] == 'teacher' ? Role.teacher : Role.student,
        );
      });

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_authMessage(e));
    }
  }

  @override
  Future<void> register({required String name, required String email, required String password, required Role role}) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      await _db.collection('users').doc(cred.user!.uid).set({
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'role': role.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      // authStateChanges fired before the profile existed; reload it
      await cred.user!.reload();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_authMessage(e));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  String _authMessage(FirebaseAuthException e) => switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Incorrect email or password.',
        'email-already-in-use' => 'An account with this email already exists.',
        'weak-password' => 'Choose a stronger password (at least 8 characters).',
        'invalid-email' => 'That email address is not valid.',
        'network-request-failed' => 'No internet connection. Try again.',
        _ => e.message ?? 'Something went wrong. Try again.',
      };

  // --- classes ------------------------------------------------------------

  ClassRoom _classFrom(DocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data()!;
    return ClassRoom(
      id: d.id,
      name: data['name'] as String,
      courseCode: data['courseCode'] as String? ?? '',
      teacherId: data['teacherId'] as String,
      teacherName: data['teacherName'] as String? ?? '',
      joinCode: data['joinCode'] as String? ?? '',
      studentIds: List<String>.from(data['studentIds'] as List? ?? const []),
    );
  }

  @override
  Stream<List<ClassRoom>> classesFor(AppUser user) {
    final query = user.isTeacher
        ? _classes.where('teacherId', isEqualTo: user.uid)
        : _classes.where('studentIds', arrayContains: user.uid);
    return query.snapshots().map((s) => s.docs.map(_classFrom).toList()..sort((a, b) => a.name.compareTo(b.name)));
  }

  @override
  Future<ClassRoom> createClass(AppUser teacher, {required String name, required String courseCode}) async {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final joinCode = List.generate(6, (_) => alphabet[random.nextInt(alphabet.length)]).join();
    final ref = await _classes.add({
      'name': name.trim(),
      'courseCode': courseCode.trim().toUpperCase(),
      'teacherId': teacher.uid,
      'teacherName': teacher.name,
      'joinCode': joinCode,
      'studentIds': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
    });
    return _classFrom(await ref.get());
  }

  @override
  Future<ClassRoom> joinClass(AppUser student, String joinCode) async {
    try {
      final result = await _functions.httpsCallable('joinClass').call({'joinCode': joinCode.trim()});
      // callable results arrive as Map<Object?, Object?>
      final data = Map<String, dynamic>.from(result.data as Map);
      return _classFrom(await _classes.doc(data['classId'] as String).get());
    } on FirebaseFunctionsException catch (e) {
      throw AuthException(e.message ?? 'Could not join the class.');
    }
  }

  // --- sessions -----------------------------------------------------------

  CollectionReference<Map<String, dynamic>> _sessionsOf(String classId) => _classes.doc(classId).collection('sessions');

  Session _sessionFrom(String classId, DocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data()!;
    return Session(
      id: d.id,
      classId: classId,
      startedAt: (data['startedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      open: data['open'] as bool? ?? false,
      attendeeCount: (data['attendeeCount'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Stream<List<Session>> sessions(String classId) => _sessionsOf(classId)
      .orderBy('startedAt', descending: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) _sessionFrom(classId, d)]);

  @override
  Future<(Session, String)> startSession(ClassRoom classRoom) async {
    final random = Random.secure();
    final secret = List.generate(32, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final ref = _sessionsOf(classRoom.id).doc();
    final batch = _db.batch()
      ..set(ref, {'startedAt': FieldValue.serverTimestamp(), 'open': true, 'attendeeCount': 0})
      ..set(_db.collection('sessionSecrets').doc(ref.id), {
        'secret': secret,
        'classId': classRoom.id,
        'teacherId': classRoom.teacherId,
      });
    await batch.commit();
    return (Session(id: ref.id, classId: classRoom.id, startedAt: DateTime.now(), open: true), secret);
  }

  @override
  Future<void> closeSession(Session session) => _sessionsOf(session.classId).doc(session.id).update({'open': false});

  @override
  Stream<int> attendeeCount(Session session) => _sessionsOf(session.classId)
      .doc(session.id)
      .snapshots()
      .map((d) => (d.data()?['attendeeCount'] as num?)?.toInt() ?? 0);

  @override
  Future<List<AttendanceRecord>> attendance(String classId) async {
    final sessions = await _sessionsOf(classId).get();
    final records = <AttendanceRecord>[];
    final me = _current;
    for (final s in sessions.docs) {
      // the rules let students read only their own attendance documents
      final List<DocumentSnapshot<Map<String, dynamic>>> rows;
      if (me != null && !me.isTeacher) {
        final doc = await s.reference.collection('attendance').doc(me.uid).get();
        rows = doc.exists ? [doc] : [];
      } else {
        rows = (await s.reference.collection('attendance').get()).docs;
      }
      for (final r in rows) {
        records.add(AttendanceRecord(
          sessionId: s.id,
          studentId: r.id,
          studentName: r.data()?['studentName'] as String? ?? '',
          at: (r.data()?['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
        ));
      }
    }
    return records;
  }

  @override
  Future<CheckInResult> checkIn(AppUser student, String scannedPayload) async {
    try {
      final result = await _functions.httpsCallable('checkIn').call({'payload': scannedPayload});
      final data = Map<String, dynamic>.from(result.data as Map);
      return CheckInResult.success(data['className'] as String? ?? 'your class');
    } on FirebaseFunctionsException catch (e) {
      return CheckInResult.failure(e.message ?? 'Check-in failed. Try again.');
    }
  }
}
