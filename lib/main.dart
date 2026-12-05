import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'src/app.dart';
import 'src/data/firebase_backend.dart';
import 'src/data/memory_backend.dart';

/// Pass --dart-define=DEMO=true to run without Firebase, on seeded sample data.
const demoMode = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (demoMode || !DefaultFirebaseOptions.isConfigured) {
    final backend = MemoryBackend();
    await backend.seedDemo();
    runApp(CampusAttendApp(auth: backend, classes: backend, demo: true));
    return;
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final backend = FirebaseBackend();
  runApp(CampusAttendApp(auth: backend, classes: backend));
}
