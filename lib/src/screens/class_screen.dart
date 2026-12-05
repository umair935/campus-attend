import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repositories.dart';
import '../domain/attendance_stats.dart';
import '../domain/models.dart';
import 'live_session_screen.dart';

class ClassScreen extends StatelessWidget {
  const ClassScreen({
    super.key,
    required this.user,
    required this.classRoom,
    required this.classes,
    required this.clock,
  });

  final AppUser user;
  final ClassRoom classRoom;
  final ClassRepository classes;
  final DateTime Function() clock;

  Future<void> _start(BuildContext context) async {
    final (session, secret) = await classes.startSession(classRoom);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LiveSessionScreen(
        classRoom: classRoom,
        session: session,
        secret: secret,
        classes: classes,
        clock: clock,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(classRoom.name)),
      body: StreamBuilder<List<Session>>(
        stream: classes.sessions(classRoom.id),
        builder: (context, snapshot) {
          final sessions = snapshot.data ?? const <Session>[];
          return FutureBuilder<List<AttendanceRecord>>(
            // refetch whenever the session list or a session's count changes
            key: ValueKey(sessions.map((s) => '${s.id}:${s.attendeeCount}').join(',')),
            future: classes.attendance(classRoom.id),
            builder: (context, records) {
              final rows = records.data ?? const <AttendanceRecord>[];
              return user.isTeacher
                  ? _TeacherView(classRoom: classRoom, sessions: sessions, records: rows, onStart: () => _start(context))
                  : _StudentView(user: user, classRoom: classRoom, sessions: sessions, records: rows);
            },
          );
        },
      ),
    );
  }
}

class _TeacherView extends StatelessWidget {
  const _TeacherView({required this.classRoom, required this.sessions, required this.records, required this.onStart});

  final ClassRoom classRoom;
  final List<Session> sessions;
  final List<AttendanceRecord> records;
  final VoidCallback onStart;

  /// CSV with one row per student and one column per session.
  String _csv() {
    final ordered = sessions.reversed.toList();
    final byStudent = <String, Set<String>>{};
    final names = <String, String>{};
    for (final r in records) {
      byStudent.putIfAbsent(r.studentId, () => {}).add(r.sessionId);
      names[r.studentId] = r.studentName;
    }
    final header = ['Student', for (final s in ordered) _date(s.startedAt), 'Attended', 'Percent'];
    final lines = [header.join(',')];
    for (final id in classRoom.studentIds) {
      final attended = byStudent[id] ?? {};
      final stats = AttendanceStats(attended: attended.length, total: ordered.length);
      lines.add([
        '"${(names[id] ?? id).replaceAll('"', '""')}"',
        for (final s in ordered) attended.contains(s.id) ? 'P' : 'A',
        '${attended.length}',
        stats.percentage.toStringAsFixed(0),
      ].join(','));
    }
    return lines.join('\n');
  }

  static String _date(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final perStudent = <String, (String, int)>{};
    for (final r in records) {
      final prev = perStudent[r.studentId];
      perStudent[r.studentId] = (r.studentName, (prev?.$2 ?? 0) + 1);
    }
    final open = sessions.where((s) => s.open).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            title: const Text('Class code'),
            subtitle: Text('Students join with this code (${classRoom.studentIds.length} joined)'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SelectableText(classRoom.joinCode, key: const ValueKey('join-code'), style: theme.textTheme.titleLarge),
                IconButton(
                  tooltip: 'Copy class code',
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: classRoom.joinCode)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onStart,
          icon: const Icon(Icons.qr_code_2),
          label: Text(open.isEmpty ? 'Start attendance' : 'Start a new session'),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: Text('Students', style: theme.textTheme.titleMedium)),
            TextButton.icon(
              onPressed: sessions.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: _csv()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Attendance copied as CSV. Paste it into Excel or Sheets.')),
                        );
                      }
                    },
              icon: const Icon(Icons.table_view_outlined),
              label: const Text('Copy CSV'),
            ),
          ],
        ),
        if (classRoom.studentIds.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No students have joined yet.'))
        else
          for (final id in classRoom.studentIds)
            Builder(builder: (context) {
              final entry = perStudent[id];
              final stats = AttendanceStats(attended: entry?.$2 ?? 0, total: sessions.length);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry?.$1 ?? 'Student'),
                subtitle: Text('${stats.attended} of ${stats.total} classes'),
                trailing: Text(
                  '${stats.percentage.toStringAsFixed(0)}%',
                  style: theme.textTheme.titleMedium?.copyWith(color: stats.isShort ? theme.colorScheme.error : null),
                ),
              );
            }),
        const SizedBox(height: 16),
        Text('Sessions', style: theme.textTheme.titleMedium),
        if (sessions.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No sessions yet.')),
        for (final s in sessions)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(s.open ? Icons.radio_button_checked : Icons.event_available_outlined,
                color: s.open ? theme.colorScheme.primary : null),
            title: Text(_date(s.startedAt)),
            subtitle: Text(s.open ? 'Open now' : 'Closed'),
            trailing: Text('${s.attendeeCount} present'),
          ),
      ],
    );
  }
}

class _StudentView extends StatelessWidget {
  const _StudentView({required this.user, required this.classRoom, required this.sessions, required this.records});

  final AppUser user;
  final ClassRoom classRoom;
  final List<Session> sessions;
  final List<AttendanceRecord> records;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = {for (final r in records) if (r.studentId == user.uid) r.sessionId};
    final stats = AttendanceStats(attended: mine.length, total: sessions.length);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: stats.isShort ? theme.colorScheme.errorContainer : theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${stats.percentage.toStringAsFixed(0)}%',
                    key: const ValueKey('my-percentage'), style: theme.textTheme.displaySmall),
                Text('${stats.attended} of ${stats.total} classes attended'),
                const SizedBox(height: 8),
                Text(stats.advice, key: const ValueKey('advice')),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('${classRoom.courseCode}, ${classRoom.teacherName}', style: theme.textTheme.titleMedium),
        for (final s in sessions)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(mine.contains(s.id) ? Icons.check_circle : Icons.cancel_outlined,
                color: mine.contains(s.id) ? Colors.green : theme.colorScheme.error),
            title: Text('${s.startedAt.day}/${s.startedAt.month}/${s.startedAt.year}'),
            subtitle: Text(mine.contains(s.id) ? 'Present' : (s.open ? 'Open now, scan the code to check in' : 'Absent')),
          ),
      ],
    );
  }
}
