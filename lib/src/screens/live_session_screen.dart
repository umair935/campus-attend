import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/repositories.dart';
import '../domain/models.dart';
import '../domain/qr_code.dart';

/// Shown on the teacher's screen or projector while students check in.
class LiveSessionScreen extends StatefulWidget {
  const LiveSessionScreen({
    super.key,
    required this.classRoom,
    required this.session,
    required this.secret,
    required this.classes,
    required this.clock,
  });

  final ClassRoom classRoom;
  final Session session;
  final String secret;
  final ClassRepository classes;
  final DateTime Function() clock;

  @override
  State<LiveSessionScreen> createState() => _LiveSessionScreenState();
}

class _LiveSessionScreenState extends State<LiveSessionScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _close() async {
    await widget.classes.closeSession(widget.session);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = widget.clock();
    final payload = CheckInCode.payload(
      secret: widget.secret,
      classId: widget.classRoom.id,
      sessionId: widget.session.id,
      at: now,
    );
    final left = CheckInCode.secondsLeft(now);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.classRoom.courseCode} check-in')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(widget.classRoom.name, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: QrImageView(
                  key: ValueKey(payload),
                  data: payload,
                  size: 280,
                  backgroundColor: Colors.white,
                  semanticsLabel: 'Check-in code',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 220,
                child: LinearProgressIndicator(value: left / CheckInCode.stepSeconds),
              ),
              const SizedBox(height: 8),
              Text('New code in $left s', key: const ValueKey('countdown')),
              const SizedBox(height: 24),
              StreamBuilder<int>(
                stream: widget.classes.attendeeCount(widget.session),
                builder: (context, snapshot) {
                  final count = snapshot.data ?? 0;
                  final total = widget.classRoom.studentIds.length;
                  return Text('$count of $total checked in',
                      key: const ValueKey('attendee-count'), style: theme.textTheme.titleLarge);
                },
              ),
              const SizedBox(height: 8),
              Text(
                'Students open Campus Attend and scan this code. It changes every ${CheckInCode.stepSeconds} seconds, '
                'so a forwarded photo stops working almost at once.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              FilledButton.tonal(onPressed: _close, child: const Text('Close session')),
            ],
          ),
        ),
      ),
    );
  }
}
