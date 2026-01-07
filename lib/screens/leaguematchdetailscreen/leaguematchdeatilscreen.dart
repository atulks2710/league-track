import 'dart:async';
import 'package:appdemo/services/player_stats_service.dart';
import 'package:appdemo/services/points_service.dart';
import 'package:appdemo/widgets/goal_picker_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class LeagueMatchDetailScreen extends StatefulWidget {
  final String tournamentId;
  final String fixtureId;
  final Map<String, dynamic> tournamentData;

  const LeagueMatchDetailScreen({
    Key? key,
    required this.tournamentId,
    required this.fixtureId,
    required this.tournamentData,
  }) : super(key: key);

  @override
  _LeagueMatchDetailScreenState createState() =>
      _LeagueMatchDetailScreenState();
}

class _LeagueMatchDetailScreenState extends State<LeagueMatchDetailScreen> {
  late final bool isHost;
  final TextEditingController _homeScoreCtrl = TextEditingController();
  final TextEditingController _awayScoreCtrl = TextEditingController();

  final Map<String, int> _homeMetrics = {};
  final Map<String, int> _awayMetrics = {};

  bool _initialized = false;
  bool _pointsApplyTriggered = false;

  final PointsService _pointsService = PointsService();
  final PlayerStatsService _playerStatsService = PlayerStatsService();

  DocumentReference get _fixtureRef => FirebaseFirestore.instance
      .collection('tournaments')
      .doc(widget.tournamentId)
      .collection('fixtures')
      .doc(widget.fixtureId);

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final creatorId = widget.tournamentData['creatorId'] as String? ?? '';
    isHost = uid == creatorId;
  }

  @override
  void dispose() {
    _homeScoreCtrl.dispose();
    _awayScoreCtrl.dispose();
    super.dispose();
  }

  int _toInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) {
      final i = int.tryParse(v);
      if (i != null) return i;
      final d = double.tryParse(v);
      if (d != null) return d.toInt();
      return 0;
    }
    return 0;
  }


  // Opens GoalPickerPage (automatically shows dialog), waits nullable Map result,
  // increments fixture score transactionally and player goals via PlayerStatsService.
 // increments fixture score transactionally and player goals via PlayerStatsService.
Future<void> _incrementHomeGoal() async {
  if (!isHost) return;

  final snap = await _fixtureRef.get();
  final data = snap.data() as Map<String, dynamic>? ?? {};
  final homeTeamId = (data['teamHomeId'] as String?) ?? (data['teamHome'] as String?);
  if (homeTeamId == null) return;

  final Map<String, dynamic>? result = await Navigator.of(context).push<Map<String, dynamic>?>(
    MaterialPageRoute(builder: (_) => GoalPickerPage(tournId: widget.tournamentId, teamId: homeTeamId)),
  );
  if (result == null) return;

  // increment fixture home score in a transaction
  try {
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final f = await tx.get(_fixtureRef);
      final remote = (f.data() as Map<String, dynamic>?)?['scoreHome'];
      final remoteInt = (remote is num) ? remote.toInt() : int.tryParse('$remote') ?? 0;
      tx.update(_fixtureRef, {'scoreHome': remoteInt + 1});
    });
  } catch (_) {}

  // update scorer goals in PlayerStatsService
  final scorerIndex = result['scorerIndex'] as int;
  await _playerStatsService.incrementPlayerGoals(
    tournId: widget.tournamentId,
    teamId: homeTeamId,
    playerIndex: scorerIndex,
    incrementBy: 1,
  );

  // ✅ Add scorer info to subcollection
  await _fixtureRef.collection('goals').add({
    'teamId': homeTeamId,
    'playerName': result['scorerName'],
    'timestamp': FieldValue.serverTimestamp(),
  });

  setState(() {
    final prevLocal = int.tryParse(_homeScoreCtrl.text) ?? 0;
    _homeScoreCtrl.text = (prevLocal + 1).toString();
  });
}

Future<void> _incrementAwayGoal() async {
  if (!isHost) return;

  final snap = await _fixtureRef.get();
  final data = snap.data() as Map<String, dynamic>? ?? {};
  final awayTeamId = (data['teamAwayId'] as String?) ?? (data['teamAway'] as String?);
  if (awayTeamId == null) return;

  final Map<String, dynamic>? result = await Navigator.of(context).push<Map<String, dynamic>?>(
    MaterialPageRoute(builder: (_) => GoalPickerPage(tournId: widget.tournamentId, teamId: awayTeamId)),
  );
  if (result == null) return;

  try {
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final f = await tx.get(_fixtureRef);
      final remote = (f.data() as Map<String, dynamic>?)?['scoreAway'];
      final remoteInt = (remote is num) ? remote.toInt() : int.tryParse('$remote') ?? 0;
      tx.update(_fixtureRef, {'scoreAway': remoteInt + 1});
    });
  } catch (_) {}

  final scorerIndex = result['scorerIndex'] as int;
  await _playerStatsService.incrementPlayerGoals(
    tournId: widget.tournamentId,
    teamId: awayTeamId,
    playerIndex: scorerIndex,
    incrementBy: 1,
  );

  // ✅ Add scorer info to subcollection
  await _fixtureRef.collection('goals').add({
    'teamId': awayTeamId,
    'playerName': result['scorerName'],
    'timestamp': FieldValue.serverTimestamp(),
  });

  setState(() {
    final prevLocal = int.tryParse(_awayScoreCtrl.text) ?? 0;
    _awayScoreCtrl.text = (prevLocal + 1).toString();
  });
}
  Future<void> _saveMetricsAndScores() async {
    if (!isHost) return;
    await _fixtureRef.update({
      'scoreHome':
          int.tryParse(_homeScoreCtrl.text.trim()) ?? _toInt(_homeScoreCtrl.text),
      'scoreAway':
          int.tryParse(_awayScoreCtrl.text.trim()) ?? _toInt(_awayScoreCtrl.text),
      'metricsHome': _homeMetrics,
      'metricsAway': _awayMetrics,
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Future<void> _promptDurations() async {
    if (!isHost) return;
    final key = GlobalKey<FormState>();
    int? firstMin, secondMin;

    final result = await showDialog<bool?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Half Durations'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              decoration: const InputDecoration(labelText: 'First Half (min)'),
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return (n == null || n <= 0) ? 'Enter a positive integer' : null;
              },
              onSaved: (v) => firstMin = int.tryParse(v ?? ''),
            ),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Second Half (min)'),
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return (n == null || n <= 0) ? 'Enter a positive integer' : null;
              },
              onSaved: (v) => secondMin = int.tryParse(v ?? ''),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () async {
            if (!key.currentState!.validate()) return;
            key.currentState!.save();
            await _fixtureRef.update({
              'matchStatus': 'firstHalf',
              'matchStartTime': FieldValue.serverTimestamp(),
              'phaseStart': FieldValue.serverTimestamp(),
              'firstHalfDuration': firstMin,
              'secondHalfDuration': secondMin,
              'elapsedSeconds': 0,
              'pointsProcessed': false,
            });
            if (!mounted) return;
            Navigator.pop(ctx, true);
          }, child: const Text('Start Match')),
        ],
      ),
    );

    if (result == true) if (mounted) ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('First half started')));
  }

  Future<void> _startSecondHalf() async {
    if (!isHost) return;
    final snap = await _fixtureRef.get();
    final doc = snap.data() as Map<String, dynamic>? ?? {};
    final persisted = (doc['elapsedSeconds'] is num) ? (doc['elapsedSeconds'] as num).toInt() : 0;
    await _fixtureRef.update({
      'matchStatus': 'secondHalf',
      'phaseStart': FieldValue.serverTimestamp(),
      'elapsedSeconds': persisted,
    });
  }

  Future<void> _finishMatch() async {
    if (!isHost) return;
    try {
      await _fixtureRef.update({
        'matchStatus': 'fullTime',
        'phaseEnd': FieldValue.serverTimestamp(),
      });
      await _applyFinalResultToPointsTable();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Match finished and points updated')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Failed to finish match: $e')));
    }
  }

  Future<void> _applyFinalResultToPointsTable() async {
    final snap = await _fixtureRef.get();
    if (!snap.exists) return;
    final data = snap.data() as Map<String, dynamic>? ?? {};

    if ((data['matchStatus'] as String?) != 'fullTime') return;
    if (data['pointsProcessed'] == true) return;

    final homeTeamId =
        (data['teamHomeId'] as String?) ?? (data['teamHome'] as String?);
    final awayTeamId =
        (data['teamAwayId'] as String?) ?? (data['teamAway'] as String?);
    if (homeTeamId == null || awayTeamId == null) return;

    int _asInt(dynamic v) {
      if (v == null) return 0;
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? (double.tryParse(v)?.toInt() ?? 0);
      return 0;
    }

    final homeGoals = _asInt(data['scoreHome']);
    final awayGoals = _asInt(data['scoreAway']);

    try {
      await _pointsService.applyMatchResult(
        tournId: widget.tournamentId,
        homeTeamId: homeTeamId,
        awayTeamId: awayTeamId,
        homeGoals: homeGoals,
        awayGoals: awayGoals,
        homeTeamName: data['teamHome'] as String?,
        awayTeamName: data['teamAway'] as String?,
      );

      await _fixtureRef.update({'pointsProcessed': true});
    } catch (e) {
      debugPrint('Failed to apply points via PointsService: $e');
      rethrow;
    }
  }

  int _computeDisplayElapsed(Map<String, dynamic> data) {
    final status = data['matchStatus'] as String? ?? 'notStarted';
    final firstHalf = (data['firstHalfDuration'] is num) ? (data['firstHalfDuration'] as num).toInt() : 45;
    final secondHalf = (data['secondHalfDuration'] is num) ? (data['secondHalfDuration'] as num).toInt() : 45;
    final phaseTs = data['phaseStart'] as Timestamp?;
    final phaseStart = phaseTs?.toDate();
    final persisted = (data['elapsedSeconds'] is num) ? (data['elapsedSeconds'] as num).toInt() : 0;

    if ((status == 'firstHalf' || status == 'secondHalf') && phaseStart != null) {
      final added = DateTime.now().difference(phaseStart).inSeconds;
      final totalTarget = (firstHalf + secondHalf) * 60;
      return (persisted + added).clamp(0, totalTarget);
    }
    return persisted;
  }

  String _formatMMSS(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
@override
Widget build(BuildContext context) {
  final metricsConfig = widget.tournamentData['tournamentMetrics'] as Map<String, dynamic>? ?? {};

  return Scaffold(
    appBar: AppBar(title: const Text('Match Details')),
    body: StreamBuilder<DocumentSnapshot>(
      stream: _fixtureRef.snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snap.hasData || !snap.data!.exists) {
          return const Center(child: Text('Match not found'));
        }

        final data = snap.data!.data()! as Map<String, dynamic>;
        final status = data['matchStatus'] as String? ?? 'notStarted';
        final home = data['teamHome'] as String? ?? '';
        final away = data['teamAway'] as String? ?? '';
        final homeTeamId = data['teamHomeId'] as String?;
        final awayTeamId = data['teamAwayId'] as String?;
        final curHome = (data['scoreHome'] is num) ? (data['scoreHome'] as num).toInt() : _toInt(data['scoreHome']);
        final curAway = (data['scoreAway'] is num) ? (data['scoreAway'] as num).toInt() : _toInt(data['scoreAway']);
        final processed = data['pointsProcessed'] == true;

        if (!_initialized) {
          _initialized = true;
          _homeScoreCtrl.text = curHome.toString();
          _awayScoreCtrl.text = curAway.toString();
          _homeMetrics
            ..clear()
            ..addEntries(((data['metricsHome'] as Map<String, dynamic>?) ?? {}).entries.map((e) => MapEntry(e.key, _toInt(e.value))));
          _awayMetrics
            ..clear()
            ..addEntries(((data['metricsAway'] as Map<String, dynamic>?) ?? {}).entries.map((e) => MapEntry(e.key, _toInt(e.value))));
        }

        if (status == 'fullTime' && !processed && !_pointsApplyTriggered && isHost) {
          _pointsApplyTriggered = true;
          _applyFinalResultToPointsTable();
        }

        final editable = isHost && status != 'fullTime';

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  // ✅ Home team + scorers
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: _fixtureRef.collection('goals').orderBy('timestamp').snapshots(),
                      builder: (ctx, snap) {
                        final goals = snap.hasData
                            ? snap.data!.docs.map((d) => d.data() as Map<String, dynamic>).toList()
                            : <Map<String, dynamic>>[];
                        final homeGoals = goals.where((g) => g['teamId'] == homeTeamId).toList();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(home, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                if (editable)
                                  IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: _incrementHomeGoal)
                                else
                                  const SizedBox(width: 48),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: _homeScoreCtrl,
                                    textAlign: TextAlign.center,
                                    keyboardType: TextInputType.number,
                                    readOnly: !editable,
                                    decoration: const InputDecoration(border: UnderlineInputBorder()),
                                  ),
                                ),
                              ],
                            ),
                            // ✅ Show home scorers
                            ...homeGoals.map((g) {
                              final ts = g['timestamp'] as Timestamp?;
                              final minute = ts != null ? ts.toDate().minute : null;
                              return Text(
                                '${g['playerName']} ${minute != null ? "$minute'" : ""}',
                                style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                              );
                            }),
                          ],
                        );
                      },
                    ),
                  ),

                  Expanded(
                    child: Center(
                      child: MatchTimerLabel(fixtureRef: _fixtureRef, isHost: isHost),
                    ),
                  ),

                  // ✅ Away team + scorers
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: _fixtureRef.collection('goals').orderBy('timestamp').snapshots(),
                      builder: (ctx, snap) {
                        final goals = snap.hasData
                            ? snap.data!.docs.map((d) => d.data() as Map<String, dynamic>).toList()
                            : <Map<String, dynamic>>[];
                        final awayGoals = goals.where((g) => g['teamId'] == awayTeamId).toList();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(away, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _awayScoreCtrl,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              readOnly: !editable,
                              decoration: const InputDecoration(border: UnderlineInputBorder()),
                            ),
                            // ✅ Show away scorers
                            ...awayGoals.map((g) {
                              final ts = g['timestamp'] as Timestamp?;
                              final minute = ts != null ? ts.toDate().minute : null;
                              return Text(
                                '${g['playerName']} ${minute != null ? "$minute'" : ""}',
                                style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                              );
                            }),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),
              const Text('Stats', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (metricsConfig.isEmpty)
                const Text('No stats enabled for this tournament.')
              else
                Column(
                  children: metricsConfig.keys.where((k) => metricsConfig[k] == true).map((key) {
                    final homeVal = _homeMetrics[key] ?? 0;
                    final awayVal = _awayMetrics[key] ?? 0;
                    final label = '${key[0].toUpperCase()}${key.substring(1)}';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: Row(
                              children: [
                                if (editable)
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () async {
                                      _homeMetrics[key] = (_homeMetrics[key] ?? 0) + 1;
                                      await _fixtureRef.update({'metricsHome.$key': _homeMetrics[key]});
                                      setState(() {});
                                    },
                                  )
                                else
                                  const SizedBox(width: 48),
                                Expanded(
                                  child: Text(
                                    homeVal.toString(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Text(
                                    awayVal.toString(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                if (editable)
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () async {
                                      _awayMetrics[key] = (_awayMetrics[key] ?? 0) + 1;
                                      await _fixtureRef.update({'metricsAway.$key': _awayMetrics[key]});
                                      setState(() {});
                                    },
                                  )
                                else
                                  const SizedBox(width: 48),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              const SizedBox(height: 100), // leave space above bottom bar
            ],
          ),
        );
      },
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(12),
      child: StreamBuilder<DocumentSnapshot>(
        stream: _fixtureRef.snapshots(),
        builder: (ctx, snap) {
          final data = (snap.hasData && snap.data!.exists)
              ? (snap.data!.data() as Map<String, dynamic>)
              : <String, dynamic>{};
          final status = data['matchStatus'] as String? ?? 'notStarted';
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton(
                                onPressed: status == 'notStarted'
                    ? _promptDurations
                    : (status == 'halfTime' && isHost ? _startSecondHalf : null),
                child: Text(status == 'notStarted' ? 'Start Match' : 'Start 2nd Half'),
              ),
              const SizedBox(width: 16),
              ElevatedButton(
                onPressed: status == 'fullTime' ? null : (isHost ? _finishMatch : null),
                child: const Text('Finish Match'),
              ),
            ],
          );
        },
      ),
    ),
  );
}
}

/// MatchTimerLabel (isolated per-second updates and host monitor)
class MatchTimerLabel extends StatefulWidget {
  final DocumentReference fixtureRef;
  final bool isHost;
  const MatchTimerLabel({Key? key, required this.fixtureRef, required this.isHost}) : super(key: key);

  @override
  _MatchTimerLabelState createState() => _MatchTimerLabelState();
}

class _MatchTimerLabelState extends State<MatchTimerLabel> {
  late StreamSubscription<DocumentSnapshot> _sub;
  Timer? _tick;
  String _status = 'notStarted';
  DateTime? _phaseStart;
  int _persistedElapsed = 0;
  int _firstHalf = 45;
  int _secondHalf = 45;

  @override
  void initState() {
    super.initState();
    _sub = widget.fixtureRef.snapshots().listen(_onDoc);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_status == 'firstHalf' || _status == 'secondHalf') setState(() {});
    });
  }

  void _onDoc(DocumentSnapshot snap) {
    if (!mounted) return;
    if (!snap.exists) return;
    final data = snap.data() as Map<String, dynamic>;
    setState(() {
      _status = data['matchStatus'] as String? ?? 'notStarted';
      final phaseTs = data['phaseStart'] as Timestamp?;
      _phaseStart = phaseTs?.toDate();
      _persistedElapsed = (data['elapsedSeconds'] is num) ? (data['elapsedSeconds'] as num).toInt() : 0;
      _firstHalf = (data['firstHalfDuration'] is num) ? (data['firstHalfDuration'] as num).toInt() : _firstHalf;
      _secondHalf = (data['secondHalfDuration'] is num) ? (data['secondHalfDuration'] as num).toInt() : _secondHalf;
    });

    if (widget.isHost && (_status == 'firstHalf' || _status == 'secondHalf')) {
      _startHostMonitorIfNeeded();
    }
  }

  Timer? _hostMonitor;
  void _startHostMonitorIfNeeded() {
    if (_hostMonitor != null) return;

    _hostMonitor = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (!mounted) {
        t.cancel();
        _hostMonitor = null;
        return;
      }
      final snap = await widget.fixtureRef.get();
      if (!snap.exists) {
        t.cancel();
        _hostMonitor = null;
        return;
      }
      final doc = snap.data() as Map<String, dynamic>;
      final currentStatus = doc['matchStatus'] as String? ?? 'notStarted';
      final phaseTs = doc['phaseStart'] as Timestamp?;
      final phaseStartLocal = phaseTs?.toDate();
      final persisted = (doc['elapsedSeconds'] is num) ? (doc['elapsedSeconds'] as num).toInt() : 0;
      final firstTarget = _firstHalf * 60;
      final totalTarget = (_firstHalf + _secondHalf) * 60;

      int elapsedNow = persisted;
      if (phaseStartLocal != null && (currentStatus == 'firstHalf' || currentStatus == 'secondHalf')) {
        final added = DateTime.now().difference(phaseStartLocal).inSeconds;
        elapsedNow = (persisted + added).clamp(0, totalTarget);
      }

      if (currentStatus == 'firstHalf' && elapsedNow >= firstTarget) {
        try {
          await widget.fixtureRef.update({
            'matchStatus': 'halfTime',
            'elapsedSeconds': firstTarget,
            'phaseStart': FieldValue.delete(),
          });
        } catch (_) {}
        t.cancel();
        _hostMonitor = null;
        return;
      }

      if (currentStatus == 'secondHalf' && elapsedNow >= totalTarget) {
        try {
          await widget.fixtureRef.update({
            'matchStatus': 'fullTime',
            'elapsedSeconds': totalTarget,
          });
        } catch (_) {}
        t.cancel();
        _hostMonitor = null;
        return;
      }

      if (currentStatus != _status) {
        t.cancel();
        _hostMonitor = null;
        return;
      }
    });
  }

  int _computeDisplayElapsedSeconds() {
    final persisted = _persistedElapsed;
    if ((_status == 'firstHalf' || _status == 'secondHalf') && _phaseStart != null) {
      final added = DateTime.now().difference(_phaseStart!).inSeconds;
      final totalTarget = (_firstHalf + _secondHalf) * 60;
      return (persisted + added).clamp(0, totalTarget);
    }
    return persisted;
  }

  String _formatMMSS(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  void dispose() {
    _sub.cancel();
    _tick?.cancel();
    _hostMonitor?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final display = _computeDisplayElapsedSeconds();
    String label;
    if (_status == 'notStarted') label = 'Not started';
    else if (_status == 'halfTime') label = 'Half Time';
    else if (_status == 'fullTime') label = 'Full Time';
    else if (_status == 'firstHalf') label = '1st Half';
    else if (_status == 'secondHalf') label = '2nd Half';
    else label = _status;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(_formatMMSS(display), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ],
    );
  }
}