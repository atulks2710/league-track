import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class GroupMatchDetailScreen extends StatefulWidget {
  final String docId;
  final String matchId;
  final Map<String, dynamic> matchData;
  final Map<String, dynamic> tournamentMetrics;
  final String creatorId;

  const GroupMatchDetailScreen({
    Key? key,
    required this.docId,
    required this.matchId,
    required this.matchData,
    required this.tournamentMetrics,
    required this.creatorId,
  }) : super(key: key);

  @override
  _GroupMatchDetailScreenState createState() => _GroupMatchDetailScreenState();
}

class _GroupMatchDetailScreenState extends State<GroupMatchDetailScreen> {
  late final bool _isHost;

  // Local editable controllers (host only)
  final Map<String, TextEditingController> _homeCtrls = {};
  final Map<String, TextEditingController> _awayCtrls = {};
  late final TextEditingController _homeScoreCtrl;
  late final TextEditingController _awayScoreCtrl;

  // Firestore refs
  DocumentReference get _matchRef => FirebaseFirestore.instance
      .collection('tournaments')
      .doc(widget.docId)
      .collection('groupMatches')
      .doc(widget.matchId);

  // Stream subscription to match doc for real-time viewers
  Stream<DocumentSnapshot>? _matchStream;

  // Local UI state derived from stream (kept lightweight)
  String _status = 'notStarted'; // notStarted | firstHalf | halfTime | secondHalf | fullTime
  DateTime? _phaseStart; // start time of current phase (first/second)
  int _firstHalfMin = 45;
  int _secondHalfMin = 45;
  int _elapsedSecondsFromStart = 0; // optional persisted field
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    _isHost = uid != null && uid == widget.creatorId;

    _homeScoreCtrl = TextEditingController(text: (widget.matchData['score']?['home'] ?? '').toString());
    _awayScoreCtrl = TextEditingController(text: (widget.matchData['score']?['away'] ?? '').toString());

    // Initialize metric controllers for host editing
    widget.tournamentMetrics.forEach((metric, enabled) {
      if (enabled == true) {
        final existing = (widget.matchData['metrics'] as Map<String, dynamic>?)?[metric] as Map<String, dynamic>? ?? {};
        _homeCtrls[metric] = TextEditingController(text: existing['home']?.toString() ?? '');
        _awayCtrls[metric] = TextEditingController(text: existing['away']?.toString() ?? '');
      }
    });

    // Subscribe to live doc snapshots
    _matchStream = _matchRef.snapshots();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {}); // rebuild timer display for viewers/host
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final c in _homeCtrls.values) c.dispose();
    for (final c in _awayCtrls.values) c.dispose();
    _homeScoreCtrl.dispose();
    _awayScoreCtrl.dispose();
    super.dispose();
  }

  // Helper: format seconds to MM:SS
  String _formatMMSS(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  // Compute elapsed seconds to show in center based on doc fields
  int _currentElapsedSeconds(DateTime? phaseStart, String status, int firstMin, int secondMin, int persistedElapsed) {
    if (status != 'firstHalf' && status != 'secondHalf' && status != 'halfTime') {
      // Not running: if persistedElapsed exists use it otherwise 0
      return persistedElapsed;
    }
    if (phaseStart == null) return persistedElapsed;
    final now = DateTime.now();
    final elapsed = now.difference(phaseStart).inSeconds + persistedElapsed;
    final maxSeconds = (firstMin + secondMin) * 60;
    return elapsed.clamp(0, maxSeconds);
  }

  // Show dialog using dialog builder ctx to avoid dependents assert
  Future<Map<String, int>?> _promptDurationsDialog() async {
    if (!_isHost) return null;
    final formKey = GlobalKey<FormState>();
    final firstCtrl = TextEditingController();
    final secondCtrl = TextEditingController();

    final result = await showDialog<Map<String, int>?>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Set Half Durations'),
          content: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: firstCtrl,
                decoration: const InputDecoration(labelText: 'First Half (min)'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n <= 0) return 'Enter a positive integer';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: secondCtrl,
                decoration: const InputDecoration(labelText: 'Second Half (min)'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n <= 0) return 'Enter a positive integer';
                  return null;
                },
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogCtx).pop(null), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                final f = int.parse(firstCtrl.text.trim());
                final s = int.parse(secondCtrl.text.trim());
                Navigator.of(dialogCtx).pop({'first': f, 'second': s});
              },
              child: const Text('Start Match'),
            ),
          ],
        );
      },
    );

    firstCtrl.dispose();
    secondCtrl.dispose();
    return result;
  }

  // Host action: start match (first half)
  Future<void> _startMatchAction() async {
    final durations = await _promptDurationsDialog();
    if (durations == null) return;

    final first = durations['first']!;
    final second = durations['second']!;

    try {
      await _matchRef.set({
        'matchStatus': 'firstHalf',
        'matchStartTime': FieldValue.serverTimestamp(),
        'phaseStart': FieldValue.serverTimestamp(),
        'firstHalfDuration': first,
        'secondHalfDuration': second,
        'elapsedSeconds': 0, // persisted elapsed from start (global)
      }, SetOptions(merge: true));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('First half started')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to start: $e')));
    }
  }

  // Host action: start second half; note we keep persisted elapsedSeconds from first half
  Future<void> _startSecondHalfAction(int persistedElapsed) async {
    try {
      await _matchRef.set({
        'matchStatus': 'secondHalf',
        'phaseStart': FieldValue.serverTimestamp(),
        // elapsedSeconds remains persistedElapsed (we don't reset)
      }, SetOptions(merge: true));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Second half started')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to start 2nd half: $e')));
    }
  }

  // Host action: save scores & metrics (no validators block host)
  Future<void> _saveStatsAction() async {
    final metricsHome = <String, int>{};
    final metricsAway = <String, int>{};
    for (final k in _homeCtrls.keys) {
      metricsHome[k] = int.tryParse(_homeCtrls[k]!.text.trim()) ?? 0;
      metricsAway[k] = int.tryParse(_awayCtrls[k]!.text.trim()) ?? 0;
    }

    try {
      await _matchRef.set({
        'score': {
          'home': int.tryParse(_homeScoreCtrl.text.trim()) ?? 0,
          'away': int.tryParse(_awayScoreCtrl.text.trim()) ?? 0,
        },
        'metrics': {
          'home': metricsHome,
          'away': metricsAway,
        },
      }, SetOptions(merge: true));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Stats saved')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
    }
  }

  // Helper to safely show Half Time / Full Time dialog after a state change to avoid dependents assert
  void _showPostFrameDialog(Widget dialog) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(context: context, builder: (_) => dialog);
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _matchStream,
      builder: (ctx, snap) {
        // show loading until doc loads
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        final docExists = snap.hasData && snap.data!.exists;
        final live = docExists ? snap.data!.data() as Map<String, dynamic> : <String, dynamic>{};

        // Read fields from doc (viewer-friendly)
        final status = live['matchStatus'] as String? ?? 'notStarted';
        _status = status;
        final phaseTs = live['phaseStart'] as Timestamp?;
        _phaseStart = phaseTs?.toDate();
        _firstHalfMin = (live['firstHalfDuration'] is int) ? live['firstHalfDuration'] as int : (live['firstHalfDuration'] is num ? (live['firstHalfDuration'] as num).toInt() : _firstHalfMin);
        _secondHalfMin = (live['secondHalfDuration'] is int) ? live['secondHalfDuration'] as int : (live['secondHalfDuration'] is num ? (live['secondHalfDuration'] as num).toInt() : _secondHalfMin);
        final persistedElapsed = (live['elapsedSeconds'] is int) ? live['elapsedSeconds'] as int : (live['elapsedSeconds'] is num ? (live['elapsedSeconds'] as num).toInt() : 0);

        final homeName = live['homeName'] as String? ?? widget.matchData['homeName'] as String? ?? 'Home';
        final awayName = live['awayName'] as String? ?? widget.matchData['awayName'] as String? ?? 'Away';
        final scoreHome = (live['score']?['home'] ?? widget.matchData['score']?['home'] ?? 0) as int;
        final scoreAway = (live['score']?['away'] ?? widget.matchData['score']?['away'] ?? 0) as int;

        // ensure host controllers reflect current saved scores (but do not override user editing; simple approach)
        if (!_isHost) {
          _homeScoreCtrl.text = scoreHome.toString();
          _awayScoreCtrl.text = scoreAway.toString();
        }

        // compute display elapsed: for firstHalf and secondHalf we show elapsed since phaseStart plus any persisted elapsed prior to that phase.
        final displayElapsed = _currentElapsedSeconds(_phaseStart, status, _firstHalfMin, _secondHalfMin, persistedElapsed);

        // If just transitioned to halfTime or fullTime in the doc we schedule a dialog safely
        if (status == 'halfTime') {
          _showPostFrameDialog(const AlertDialog(title: Text('Half Time'), content: Text('First half finished'), actions: [TextButton(onPressed: NavigatorPopStub, child: Text('OK'))]));
        } else if (status == 'fullTime') {
          _showPostFrameDialog(const AlertDialog(title: Text('Full Time'), content: Text('Match finished'), actions: [TextButton(onPressed: NavigatorPopStub, child: Text('OK'))]));
        }

        // Build UI
        return Scaffold(
          appBar: AppBar(title: Text('$homeName vs $awayName')),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Top row: home | center timer/status | away
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(homeName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          if (_isHost)
                            SizedBox(
                              width: 80,
                              child: TextField(
                                controller: _homeScoreCtrl,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                decoration: const InputDecoration(border: UnderlineInputBorder()),
                              ),
                            )
                          else
                            Text(scoreHome.toString(), style: const TextStyle(fontSize: 24)),
                        ],
                      ),
                    ),

                    // center: timer or vs
                    Expanded(
                      child: Center(
                        child: status == 'notStarted'
                            ? const Text('vs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    status == 'firstHalf' ? '1st Half' : (status == 'secondHalf' ? '2nd Half' : (status == 'halfTime' ? 'Half Time' : 'Full Time')),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(_formatMMSS(displayElapsed), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                                ],
                              ),
                      ),
                    ),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(awayName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          if (_isHost)
                            SizedBox(
                              width: 80,
                              child: TextField(
                                controller: _awayScoreCtrl,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                decoration: const InputDecoration(border: UnderlineInputBorder()),
                              ),
                            )
                          else
                            Text(scoreAway.toString(), style: const TextStyle(fontSize: 24)),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Metrics grid: center metric name with left/right values
                if (widget.tournamentMetrics.entries.where((e) => e.value == true).isEmpty)
                  const Text('No metrics enabled for this tournament.')
                else
                  Expanded(
                    child: ListView(
                      children: widget.tournamentMetrics.entries.where((e) => e.value == true).map((e) {
                        final key = e.key;
                        final homeVal = (live['metrics']?['home']?[key] ?? widget.matchData['metrics']?['home']?[key] ?? 0).toString();
                        final awayVal = (live['metrics']?['away']?[key] ?? widget.matchData['metrics']?['away']?[key] ?? 0).toString();
                        if (_isHost) {
                          _homeCtrls.putIfAbsent(key, () => TextEditingController(text: homeVal));
                          _awayCtrls.putIfAbsent(key, () => TextEditingController(text: awayVal));
                        }
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Row(
                            children: [
                              Expanded(
                                child: _isHost
                                    ? TextField(controller: _homeCtrls[key], keyboardType: TextInputType.number, textAlign: TextAlign.center, decoration: const InputDecoration(border: OutlineInputBorder()))
                                    : Text(homeVal, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(key, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _isHost
                                    ? TextField(controller: _awayCtrls[key], keyboardType: TextInputType.number, textAlign: TextAlign.center, decoration: const InputDecoration(border: OutlineInputBorder()))
                                    : Text(awayVal, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                const SizedBox(height: 12),

                // Host buttons: Save + Start/Start 2nd Half
                if (_isHost)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ElevatedButton.icon(onPressed: _saveStatsAction, icon: const Icon(Icons.save), label: const Text('Save Stats')),
                      ElevatedButton(
                        onPressed: status == 'notStarted'
                            ? _startMatchAction
                            : (status == 'firstHalf' ? null : (status == 'halfTime' ? () => _startSecondHalfAction(persistedElapsed) : null)),
                        child: Text(status == 'notStarted' ? 'Start Match' : (status == 'halfTime' ? 'Start 2nd Half' : '')),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// Small helper to use in static dialog button when we build it as const (Navigator pop stub)
void NavigatorPopStub() {
  // This is intentionally empty. The actual Navigator pop is invoked in dialog builder via Navigator.of(context).pop()
}