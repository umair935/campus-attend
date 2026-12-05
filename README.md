# Campus Attend

Class attendance by QR code, built with Flutter and Firebase. The teacher shows a code that changes every 15 seconds; students scan it in the app; a Cloud Function checks the code and records attendance. A photo of the code forwarded to a friend outside the room stops working almost at once.

**Live demo:** [umair935.github.io/campus-attend/](https://umair935.github.io/campus-attend/) (runs in demo mode: sign in as `teacher@demo.app` or `ali@demo.app`, password `demo1234`)

[![CI](https://github.com/umair935/campus-attend/actions/workflows/ci.yml/badge.svg)](https://github.com/umair935/campus-attend/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat&logo=flutter&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Functions-FFCA28?style=flat&logo=firebase&logoColor=black)
![TypeScript](https://img.shields.io/badge/TypeScript-3178C6?style=flat&logo=typescript&logoColor=white)

## Features

**Teachers**
- Create classes and share a six-character join code
- Start a session and show a rotating QR code with a countdown, and watch the live count of students checked in
- Per-student attendance with percentages, shortfalls highlighted
- Copy the whole register as CSV (present/absent per session) for Excel or Google Sheets

**Students**
- Join a class with its code and check in by scanning
- Attendance percentage per class with advice against the 75% rule: how many classes can still be missed, or how many in a row are needed to recover
- History of every session, present or absent

## How check-in stays honest

```mermaid
sequenceDiagram
  participant T as Teacher app
  participant F as Firestore
  participant S as Student app
  participant C as checkIn function
  T->>F: create session + secret (secret readable by teacher only)
  loop every 15 seconds
    T->>T: code = HMAC-SHA256(secret, sessionId:step)[0..8]
  end
  S->>S: scan QR (classId, sessionId, step, code)
  S->>C: checkIn(payload)
  C->>F: read secret, session, enrolment
  C->>C: step is current or previous? HMAC matches?
  C->>F: write attendance/{uid} + increment count (transaction)
  C-->>S: Checked in
```

- **Rotating codes:** each code is valid for the current 15-second step plus one step of grace, so at most 30 seconds.
- **Server-side check:** students cannot write attendance; the Firestore rules deny every client write to `attendance`, and only the `checkIn` function (Admin SDK) records it, after verifying the HMAC, that the session is open and that the student is enrolled.
- **Enrolment:** students cannot add themselves to `studentIds`; joining goes through the `joinClass` function.
- **Secrets:** the per-session secret lives in `sessionSecrets/{id}`, readable only by the class teacher.
- **No double counting:** a transaction writes the attendance document and increments the counter only once per student.

The same code scheme is implemented in Dart (`lib/src/domain/qr_code.dart`) and TypeScript (`functions/src/codes.ts`), and both test suites check the same fixed test vector so they cannot drift apart.

## Try the demo

The app has a demo mode with sample data and no Firebase project needed:

```bash
flutter create . --platforms=android,web   # generates platform folders
flutter run -d chrome --dart-define=DEMO=true
```

Sign in with one of the demo accounts shown on the login screen: a teacher, a student with good attendance, and one below 75%. CI also builds the demo for the web and as an APK (workflow artifacts).

## Run with Firebase

1. Create a Firebase project with Email/Password sign-in, Firestore and Cloud Functions (Blaze plan, needed for Functions).
2. Deploy the rules and functions:

   ```bash
   npm --prefix functions install
   firebase deploy --only firestore:rules,functions --project <project-id>
   ```

3. Run the app with your web or Android app config:

   ```bash
   flutter run \
     --dart-define=FIREBASE_API_KEY=... \
     --dart-define=FIREBASE_PROJECT_ID=... \
     --dart-define=FIREBASE_MESSAGING_SENDER_ID=... \
     --dart-define=FIREBASE_ANDROID_APP_ID=... \
     --dart-define=FIREBASE_WEB_APP_ID=...
   ```

   Or run `flutterfire configure` and replace `lib/firebase_options.dart` with the generated file.

Anyone can register as a teacher in this version. For a real deployment, restrict the teacher role, for example with custom claims set by an admin.

## Project structure

```
lib/
  main.dart                     Firebase or demo backend
  firebase_options.dart         config from --dart-define
  src/domain/                   models, rotating codes, attendance maths (no Flutter imports)
  src/data/repositories.dart    interfaces the UI depends on
  src/data/firebase_backend.dart  Firebase Auth, Firestore and callable functions
  src/data/memory_backend.dart  same rules in memory, for tests and the demo
  src/screens/                  sign in, classes, class detail, live session, scanner
functions/
  src/codes.ts                  code scheme
  src/index.ts                  joinClass and checkIn callable functions
  test/                         code tests and Firestore rules tests
firestore.rules
```

## Tests

```bash
flutter test                         # domain, backend rules and widget tests
cd functions && npm install && npm test
firebase emulators:exec --only firestore "npm --prefix functions run test:rules"
```

CI runs `flutter analyze` and `flutter test`, builds the web demo and an APK, runs the TypeScript tests, and runs the security rules tests against the Firestore emulator.

## Author

**Umair Aslam** · [GitHub](https://github.com/umair935) · [Portfolio](https://umair935-portfolio.vercel.app)
