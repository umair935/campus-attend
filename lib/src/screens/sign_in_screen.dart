import 'package:material_ui/material_ui.dart';

import '../data/repositories.dart';
import '../domain/models.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.auth, this.demo = false});

  final AuthRepository auth;
  final bool demo;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  Role _role = Role.student;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        await widget.auth.register(name: _name.text, email: _email.text, password: _password.text, role: _role);
      } else {
        await widget.auth.signIn(_email.text, _password.text);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fillDemo(String email) {
    _email.text = email;
    _password.text = 'demo1234';
    setState(() => _register = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.qr_code_2, size: 56, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('Campus Attend', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text('Attendance by QR code, without proxies', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 24),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Sign in')),
                      ButtonSegment(value: true, label: Text('Create account')),
                    ],
                    selected: {_register},
                    onSelectionChanged: (s) => setState(() => _register = s.first),
                  ),
                  const SizedBox(height: 16),
                  if (_register) ...[
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Full name'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Email'),
                    validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: (v) => (v == null || v.length < 8) ? 'At least 8 characters' : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  if (_register) ...[
                    const SizedBox(height: 16),
                    Text('I am a', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 8),
                    SegmentedButton<Role>(
                      segments: const [
                        ButtonSegment(value: Role.student, label: Text('Student')),
                        ButtonSegment(value: Role.teacher, label: Text('Teacher')),
                      ],
                      selected: {_role},
                      onSelectionChanged: (s) => setState(() => _role = s.first),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_register ? 'Create account' : 'Sign in'),
                  ),
                  if (widget.demo) ...[
                    const SizedBox(height: 24),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Demo mode', style: theme.textTheme.titleSmall),
                            const SizedBox(height: 4),
                            const Text('Sample data, nothing is saved. Try one of these accounts:'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                ActionChip(label: const Text('Teacher'), onPressed: () => _fillDemo('teacher@demo.app')),
                                ActionChip(label: const Text('Student Ali'), onPressed: () => _fillDemo('ali@demo.app')),
                                ActionChip(label: const Text('Student Hamza'), onPressed: () => _fillDemo('hamza@demo.app')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
