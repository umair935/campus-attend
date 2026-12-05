import 'package:material_ui/material_ui.dart';

import '../data/repositories.dart';
import '../domain/models.dart';
import 'class_screen.dart';
import 'scan_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.user, required this.auth, required this.classes, required this.clock});

  final AppUser user;
  final AuthRepository auth;
  final ClassRepository classes;
  final DateTime Function() clock;

  Future<void> _createClass(BuildContext context) async {
    final result = await showDialog<(String, String)>(context: context, builder: (_) => const _NewClassDialog());
    if (result == null) return;
    await classes.createClass(user, name: result.$1, courseCode: result.$2);
  }

  Future<void> _joinClass(BuildContext context) async {
    final code = await showDialog<String>(context: context, builder: (_) => const _JoinDialog());
    if (code == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final c = await classes.joinClass(user, code);
      messenger.showSnackBar(SnackBar(content: Text('Joined ${c.name}')));
    } on AuthException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(user.isTeacher ? 'My classes' : 'Hi, ${user.name.split(' ').first}'),
        actions: [
          if (!user.isTeacher)
            IconButton(
              tooltip: 'Scan check-in code',
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ScanScreen(user: user, classes: classes)),
              ),
            ),
          IconButton(tooltip: 'Sign out', icon: const Icon(Icons.logout), onPressed: auth.signOut),
        ],
      ),
      body: StreamBuilder<List<ClassRoom>>(
        stream: classes.classesFor(user),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final list = snapshot.data!;
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  user.isTeacher
                      ? 'Create your first class, then share its join code with students.'
                      : 'Join a class with the code your teacher gives you.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: list.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = list[i];
              return ListTile(
                leading: CircleAvatar(child: Text(c.courseCode.isEmpty ? c.name[0] : c.courseCode.split('-').first)),
                title: Text(c.name),
                subtitle: Text(user.isTeacher
                    ? '${c.courseCode}, ${c.studentIds.length} ${c.studentIds.length == 1 ? 'student' : 'students'}'
                    : '${c.courseCode}, ${c.teacherName}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ClassScreen(user: user, classRoom: c, classes: classes, clock: clock),
                )),
              );
            },
          );
        },
      ),
      floatingActionButton: user.isTeacher
          ? FloatingActionButton.extended(
              onPressed: () => _createClass(context),
              icon: const Icon(Icons.add),
              label: const Text('New class'),
            )
          : FloatingActionButton.extended(
              onPressed: () => _joinClass(context),
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Join class'),
            ),
    );
  }
}

class _NewClassDialog extends StatefulWidget {
  const _NewClassDialog();

  @override
  State<_NewClassDialog> createState() => _NewClassDialogState();
}

class _NewClassDialogState extends State<_NewClassDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New class'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Class name', hintText: 'Computer Networks'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Course code', hintText: 'IT-306'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the course code' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) Navigator.of(context).pop((_name.text, _code.text));
          },
          child: const Text('Create class'),
        ),
      ],
    );
  }
}

class _JoinDialog extends StatefulWidget {
  const _JoinDialog();

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Join a class'),
      content: TextField(
        controller: _code,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        maxLength: 6,
        decoration: const InputDecoration(labelText: 'Class code', hintText: 'K7Q2MX'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(context).pop(_code.text), child: const Text('Join')),
      ],
    );
  }
}
