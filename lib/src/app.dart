import 'package:material_ui/material_ui.dart';

import 'data/repositories.dart';
import 'domain/models.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';

class CampusAttendApp extends StatelessWidget {
  const CampusAttendApp({super.key, required this.auth, required this.classes, this.demo = false, this.clock});

  final AuthRepository auth;
  final ClassRepository classes;
  final bool demo;
  final DateTime Function()? clock;

  static const _seed = Color(0xFF2457C5);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Campus Attend',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _seed), useMaterial3: true),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: StreamBuilder<AppUser?>(
        stream: auth.user,
        initialData: auth.current,
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (user == null) return SignInScreen(auth: auth, demo: demo);
          return HomeScreen(user: user, auth: auth, classes: classes, clock: clock ?? DateTime.now);
        },
      ),
    );
  }
}
