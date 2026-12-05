import 'package:campus_attend/src/app.dart';
import 'package:campus_attend/src/data/memory_backend.dart';
import 'package:campus_attend/src/domain/qr_code.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
  }

  Future<void> signIn(WidgetTester tester, String chip) async {
    await tester.tap(find.text(chip));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
  }

  testWidgets('teacher starts a session and sees students check in', (tester) async {
    tallScreen(tester);
    final now = DateTime.utc(2026, 12, 5, 9, 0, 3);
    final backend = MemoryBackend(clock: () => now);
    await backend.seedDemo();
    await tester.pumpWidget(CampusAttendApp(auth: backend, classes: backend, demo: true, clock: () => now));
    await tester.pumpAndSettle();

    await signIn(tester, 'Teacher');
    expect(find.text('My classes'), findsOneWidget);
    await tester.tap(find.text('Computer Networks'));
    await tester.pumpAndSettle();
    expect(find.text('Students'), findsOneWidget);

    await tester.tap(find.text('Start attendance'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('0 of 4 checked in'), findsOneWidget);

    // a student scans the code currently on screen
    final qr = tester.widget<QrImageView>(find.byType(QrImageView));
    final payload = (qr.key! as ValueKey<String>).value;
    expect(CheckInCode.parse(payload), isNotNull);
    await backend.signIn('ali@demo.app', 'demo1234');
    final ali = backend.current!;
    final result = await backend.checkIn(ali, payload);
    expect(result.ok, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 of 4 checked in'), findsOneWidget);
  });

  testWidgets('student below 75% sees how many classes to attend', (tester) async {
    tallScreen(tester);
    final backend = MemoryBackend();
    await backend.seedDemo();
    await tester.pumpWidget(CampusAttendApp(auth: backend, classes: backend, demo: true));
    await tester.pumpAndSettle();

    await signIn(tester, 'Student Hamza');
    expect(find.text('Hi, Hamza'), findsOneWidget);
    await tester.tap(find.text('Computer Networks'));
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Below 75%. Attend the next 8 classes to recover.'), findsOneWidget);
  });

  testWidgets('wrong password shows an error', (tester) async {
    final backend = MemoryBackend();
    await backend.seedDemo();
    await tester.pumpWidget(CampusAttendApp(auth: backend, classes: backend, demo: true));
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ali@demo.app');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'wrongpass');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect email or password.'), findsOneWidget);
  });
}
