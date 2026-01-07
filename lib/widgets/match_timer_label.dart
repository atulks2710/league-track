import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MatchTimerLabel extends StatefulWidget {
  final DocumentReference fixtureRef;
  const MatchTimerLabel({Key? key, required this.fixtureRef}) : super(key: key);

  @override
  _MatchTimerLabelState createState() => _MatchTimerLabelState();
}

class _MatchTimerLabelState extends State<MatchTimerLabel> {
  late final StreamSubscription<DocumentSnapshot> _sub;
  Timer? _ticker;

  String _status = 'notStarted';
  DateTime? _phaseStart;
  int _firstHalfMinutes = 45;
  int _secondHalfMinutes = 45;
  int _persistedElapsed = 0; // seconds saved on doc before current phase

  @override
  void initState() {
    super.initState();

    // Listen for doc updates
    _sub = widget.fixtureRef.snapshots().listen((snap) {
      if (!snap.exists) return;
      final data = snap.data() as Map<String, dynamic>;
      final status = data['matchStatus'] as String? ?? 'notStarted';
      final first = data['firstHalfDuration'];
      final second = data['secondHalfDuration'];
      final phaseTs = data['phaseStart'] as Timestamp?;
      final persisted = data['elapsedSeconds'];

      setState(() {
        _status = status;
        _firstHalfMinutes = (first is num) ? first.toInt() : _firstHalfMinutes;
        _secondHalfMinutes = (second is num) ? second.toInt() : _secondHalfMinutes;
        _phaseStart = phaseTs?.toDate();
        _persistedElapsed = (persisted is num) ? persisted.toInt() : 0;
      });
    });

    // Ticker updates UI while match is running.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_status == 'firstHalf' || _status == 'secondHalf') setState(() {});
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  int _displaySeconds() {
    if (_status == 'notStarted') return 0;

    // Running: persisted + since phaseStart (protect against future phaseStart)
    if ((_status == 'firstHalf' || _status == 'secondHalf') && _phaseStart != null) {
      final now = DateTime.now();
      if (_phaseStart!.isAfter(now)) return _persistedElapsed;
      final since = now.difference(_phaseStart!).inSeconds;
      final total = _persistedElapsed + since;
      final maxTotal = (_firstHalfMinutes + _secondHalfMinutes) * 60;
      return total.clamp(0, maxTotal);
    }

    // halfTime / fullTime: show persisted elapsed
    return _persistedElapsed;
  }

  String _formatMMSS(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_status == 'notStarted') {
      return const Text('vs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600));
    }

    if (_status == 'fullTime') {
      return const Text('Full Time', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold));
    }

    final secs = _displaySeconds();
    final label = _status == 'firstHalf'
        ? '1st Half'
        : (_status == 'secondHalf' ? '2nd Half' : (_status == 'halfTime' ? 'Half Time' : _status));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(_formatMMSS(secs), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ],
    );
  }
}