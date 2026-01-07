import 'dart:async';
import 'package:appdemo/utils/match_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class MatchDetailScreen extends StatefulWidget {
  final String tournamentId;
  final String matchId;
  final Map<String, bool> matchMetrics;
  final bool isHost;

  const MatchDetailScreen({
    Key? key,
    required this.tournamentId,
    required this.matchId,
    required this.matchMetrics,
    required this.isHost,
  }) : super(key: key);

  @override
  _MatchDetailScreenState createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  final _formKey = GlobalKey<FormState>();

  // Firestore ref
  late final DocumentReference<Map<String, dynamic>> _matchRef;

  // Regular‐time scores
  final _scoreA = TextEditingController();
  final _scoreB = TextEditingController();

  // Penalty dialog controllers + state
  final _penaltyAController = TextEditingController();
  final _penaltyBController = TextEditingController();
  int? _penaltyA;
  int? _penaltyB;
  // Man‐of‐the‐Match
  String? _manOfTheMatch;

 late String _teamA;
  late String _teamB;
String? _winnerTeam;
  // Metric controllers
  late final Map<String, TextEditingController> _metricCtrls;

  // Timer
  Timer? _ticker;
  Duration _elapsed = Duration.zero;
  Duration _baseElapsed = Duration.zero;

  // Period durations
  int _firstHalfMin = 0;
  int _secondHalfMin = 0;
  int _extraFirstMin = 0;
  int _extraSecondMin = 0;

  // halfState values
  // notStarted, firstRunning, firstDone,
  // secondRunning, secondDone,
  // extra1Running, extra1Done,
  // extra2Running, extra2Done,
  // penaltiesDone
  String _halfState = 'notStarted';

  bool _ended = false;
  bool _saving = false;

  // Goal events
  List<Map<String, dynamic>> _goalEvents = [];

  @override
  void initState() {
    super.initState();

    // Metric controllers
    _metricCtrls = {};
    widget.matchMetrics.forEach((m, on) {
      if (on) {
        _metricCtrls['${m}A'] = TextEditingController();
        _metricCtrls['${m}B'] = TextEditingController();
      }
    });

    _matchRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('knockoutMatches')
        .doc(widget.matchId);

    _matchRef.snapshots().listen(_onMatchUpdate);
  }
  /// Kick off the match by setting half durations and starting the timer.
  Future<void> _startMatch() async {
    if (_ended || _halfState != 'notStarted') return;

    final firstCtrl = TextEditingController();
    final secondCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Set Half Durations'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: firstCtrl,
              decoration: const InputDecoration(labelText: 'First half (min)'),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: secondCtrl,
              decoration: const InputDecoration(labelText: 'Second half (min)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Start')),
        ],
      ),
    );
    if (ok != true) return;

    final ff = int.tryParse(firstCtrl.text.trim()) ?? 0;
    final ss = int.tryParse(secondCtrl.text.trim()) ?? 0;
    if (ff <= 0 || ss <= 0) return;

    await _matchRef.update({
      'firstHalfMin': ff,
      'secondHalfMin': ss,
      'halfState': 'firstRunning',
      'timerStart': FieldValue.serverTimestamp(),
    });
  }
Future<void> _showManOfTheMatchDialog({
  required BuildContext context,
  required String tournamentId,
  required String teamA,
  required String teamB,
  required String matchId,
}) async {
  final players = await _loadMatchPlayers(
    tournamentId: tournamentId,
    teamA: teamA,
    teamB: teamB,
  );

  String? selectedPlayer;

  await showDialog(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: const Text('Select Man of the Match'),
        content: DropdownButtonFormField<String>(
          items: players.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
          onChanged: (value) => selectedPlayer = value,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          hint: const Text('Choose Player'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (selectedPlayer != null) {
                _saveManOfTheMatch(
                  tournamentId: tournamentId,
                  matchId: matchId,
                  playerName: selectedPlayer!,
                );
                // Refresh after save
                Navigator.of(ctx).pop();
              }
            },
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
}
Future<List<String>> _loadMatchPlayers({
  required String tournamentId,
  required String teamA,
  required String teamB,
}) async {
  final snap = await FirebaseFirestore.instance
      .collection('tournaments')
      .doc(tournamentId)
      .collection('joinedTeams')
      .where('teamName', whereIn: [teamA, teamB])
      .get();

  final players = <String>[];
  for (var doc in snap.docs) {
    final raw = doc.data()['players'] as List<dynamic>? ?? [];
    players.addAll(
      raw.map((e) => (e as Map<String, dynamic>)['name'] as String),
    );
  }

  players.sort(); // Optional, makes dropdown neater
  return players;
}
Future<void> _saveManOfTheMatch({
  required String tournamentId,
  required String matchId,
  required String playerName,
}) async {
  final matchRef = FirebaseFirestore.instance
      .collection('tournaments')
      .doc(tournamentId)
      .collection('knockoutMatches')
      .doc(matchId);

  await matchRef.set(
    { 'manOfTheMatch': playerName },
    SetOptions(merge: true),
  );
}
  /// Begin the second half when firstDone.
  Future<void> _startSecondHalf() async {
    if (_ended || _halfState != 'firstDone') return;
    await _matchRef.update({
      'halfState': 'secondRunning',
      'timerStart': FieldValue.serverTimestamp(),
    });
  }

  /// Launch extra time if tied after full time.
  Future<void> _startExtraTime() async {
    if (_ended ||
        _halfState != 'secondDone' ||
        (int.tryParse(_scoreA.text) ?? 0) != (int.tryParse(_scoreB.text) ?? 0)) {
      return;
    }

    final firstCtr = TextEditingController();
    final secondCtr = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Set Extra Time Durations'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: firstCtr,
              decoration: const InputDecoration(labelText: 'ET First half (min)'),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: secondCtr,
              decoration: const InputDecoration(labelText: 'ET Second half (min)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Start ET')),
        ],
      ),
    );
    if (ok != true) return;

    final ef = int.tryParse(firstCtr.text.trim()) ?? 0;
    final es = int.tryParse(secondCtr.text.trim()) ?? 0;
    if (ef <= 0 || es <= 0) return;

    await _matchRef.update({
      'extraFirstMin': ef,
      'extraSecondMin': es,
      'halfState': 'extra1Running',
      'timerStart': FieldValue.serverTimestamp(),
    });
  }

  /// Begin the second period of extra time.
  Future<void> _startExtraSecondHalf() async {
    if (_ended || _halfState != 'extra1Done') return;
    await _matchRef.update({
      'halfState': 'extra2Running',
      'timerStart': FieldValue.serverTimestamp(),
    });
  }

  /// End the match; freeze state and prevent further edits.
  Future<void> _endMatch() async {
    if (_ended) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('End Match'),
        content: const Text('No further edits will be allowed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('End Match')),
        ],
      ),
    );
    if (ok == true) {
      await _matchRef.update({
        'isEnded': true,
        'halfState': 'secondDone',
      });
    }
  }
  void _onMatchUpdate(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) return;
    final d = snap.data()!;
    setState(() {
        _teamA = d['teamA'] ?? '';
        _teamB = d['teamB'] ?? '';
_winnerTeam = d['winner'] as String?;

      _ended = d['isEnded'] as bool? ?? false;
      _firstHalfMin = d['firstHalfMin'] as int? ?? 0;
      _secondHalfMin = d['secondHalfMin'] as int? ?? 0;
      _extraFirstMin = d['extraFirstMin'] as int? ?? 0;
      _extraSecondMin = d['extraSecondMin'] as int? ?? 0;
      _halfState = d['halfState'] as String? ?? 'notStarted';

      // fetch penalty state
      _penaltyA = d['penaltyA'] as int?;
      _penaltyB = d['penaltyB'] as int?;

      // Timer restart
      final ts = d['timerStart'] as Timestamp?;
      if (!_ended && ts != null && _halfState.contains('Running')) {
        switch (_halfState) {
          case 'secondRunning':
            _baseElapsed = Duration(minutes: _firstHalfMin);
            break;
          case 'extra1Running':
            _baseElapsed =
                Duration(minutes: _firstHalfMin + _secondHalfMin);
            break;
          case 'extra2Running':
            _baseElapsed = Duration(
                minutes: _firstHalfMin +
                    _secondHalfMin +
                    _extraFirstMin);
            break;
          default:
            _baseElapsed = Duration.zero;
        }
        _startTicker(ts.toDate());
      } else {
        _ticker?.cancel();
        // freeze on ends
        if (_halfState == 'firstDone') {
          _elapsed = Duration(minutes: _firstHalfMin);
        } else if (_halfState == 'secondDone') {
          _elapsed = Duration(
              minutes: _firstHalfMin + _secondHalfMin);
        } else if (_halfState == 'extra1Done') {
          _elapsed = Duration(
              minutes: _firstHalfMin +
                  _secondHalfMin +
                  _extraFirstMin);
        } else if (_halfState == 'extra2Done') {
          _elapsed = Duration(
              minutes: _firstHalfMin +
                  _secondHalfMin +
                  _extraFirstMin +
                  _extraSecondMin);
        }
      }

      // regular scores
      _scoreA.text = (d['scoreA'] ?? 0).toString();
      _scoreB.text = (d['scoreB'] ?? 0).toString();
      _manOfTheMatch = d['manOfTheMatch'] as String?;
      // metrics
      final stored = (d['metrics'] as Map<String, dynamic>?) ?? {};
      widget.matchMetrics.forEach((m, on) {
        if (on) {
          _metricCtrls['${m}A']!.text =
              (stored['${m}A'] ?? 0).toString();
          _metricCtrls['${m}B']!.text =
              (stored['${m}B'] ?? 0).toString();
        }
      });

      // goals
      final raw = (d['goalEvents'] as List<dynamic>?) ?? [];
      _goalEvents = raw.cast<Map<String, dynamic>>();
    });
  }

  void _startTicker(DateTime start) {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      final diff = DateTime.now().difference(start);
      final tot = _baseElapsed + diff;
      setState(() => _elapsed = tot);

      if (_halfState == 'firstRunning' &&
          tot >= Duration(minutes: _firstHalfMin)) {
        t.cancel();
        _matchRef.update({'halfState': 'firstDone'});
      }
      if (_halfState == 'secondRunning' &&
          tot >= Duration(
              minutes: _firstHalfMin + _secondHalfMin)) {
        t.cancel();
        _matchRef.update({'halfState': 'secondDone'});
      }
      if (_halfState == 'extra1Running' &&
          tot >= Duration(
              minutes: _firstHalfMin +
                  _secondHalfMin +
                  _extraFirstMin)) {
        t.cancel();
        _matchRef.update({'halfState': 'extra1Done'});
      }
      if (_halfState == 'extra2Running' &&
          tot >= Duration(
              minutes: _firstHalfMin +
                  _secondHalfMin +
                  _extraFirstMin +
                  _extraSecondMin)) {
        t.cancel();
        _matchRef.update({'halfState': 'extra2Done'});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _scoreA.dispose();
    _scoreB.dispose();
    _penaltyAController.dispose();
    _penaltyBController.dispose();
    for (var c in _metricCtrls.values) c.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
String get _status => MatchStatus.forState(
  halfState: _halfState,
  elapsed: _elapsed,
  scoreA: _scoreA,
  scoreB: _scoreB,
  isHost: widget.isHost,
  ended: _ended,
  fmt: _fmt,    // your custom formatter
);
  /// Opens penalty dialog, stores only penalty fields, and writes to Firestore
  Future<void> _askPenalties({required String teamA, required String teamB}) async {
    // prefill
    _penaltyAController.text = '';
    _penaltyBController.text = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text("Penalty Shoot-out"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _penaltyAController,
              decoration:
                  InputDecoration(labelText: "Team A Penalties"),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _penaltyBController,
              decoration:
                  InputDecoration(labelText: "Team B Penalties"),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text("Cancel")),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text("Save")),
        ],
      ),
    );
    if (ok != true) return;

    final pA = int.tryParse(_penaltyAController.text.trim()) ?? 0;
    final pB = int.tryParse(_penaltyBController.text.trim()) ?? 0;
    setState(() {
      _penaltyA = pA;
      _penaltyB = pB;
      _halfState = 'penaltiesDone';
    });
final winner = pA > pB ? teamA : teamB;// or use team names directly
await _matchRef.update({
  'penaltyA': pA,
  'penaltyB': pB,
  'halfState': 'penaltiesDone',
  'winner': winner, // ✅ Now Firestore has the winner
});
  }
  
    Future<Map<String, List<String>>> _loadPlayers() async {
    final snap = await FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('joinedTeams')
        .get();
    final map = <String, List<String>>{};
    for (var doc in snap.docs) {
      final d = doc.data();
      final team = (d['teamName'] as String?)?.trim() ?? '';
      final raw = (d['players'] as List<dynamic>?) ?? [];
      if (team.isEmpty) continue;
      map[team] = raw
          .map((e) => (e as Map<String, dynamic>)['name'] as String)
          .toList();
    }
    return map;
  }

  Future<void> _addGoal(String team, bool isA) async {
    if (_ended) return;
    final roster = (await _loadPlayers())[team] ?? [];
    String? scorer, assist;
    final mCtrl =
        TextEditingController(text: '${_elapsed.inMinutes + 1}');

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Add Goal — $team'),
        content: StatefulBuilder(
          builder: (_, st) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                decoration:
                    InputDecoration(labelText: 'Scorer'),
                items: roster
                    .map((p) => DropdownMenuItem(
                        value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) => st(() => scorer = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                decoration: InputDecoration(
                    labelText: 'Assist (optional)'),
                items: [
                  const DropdownMenuItem(
                      value: null, child: Text('None')),
                  ...roster
                      .map((p) => DropdownMenuItem(
                          value: p, child: Text(p)))
                ],
                onChanged: (v) => st(() => assist = v),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: mCtrl,
                decoration:
                    InputDecoration(labelText: 'Minute'),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || scorer == null) return;

    final minute =
        int.tryParse(mCtrl.text.trim()) ?? _elapsed.inMinutes;
    final ev = {
      'team': team,
      'scorer': scorer,
      'assist':assist,
      'time': "$minute'"
    };
    final ups = <String, dynamic>{
      isA ? 'scoreA' : 'scoreB':
          FieldValue.increment(1),
      'goalEvents': FieldValue.arrayUnion([ev]),
      
    };
    if (assist != null) {
      ups[isA
              ? 'playerAssistsA'
              : 'playerAssistsB'] =
          FieldValue.arrayUnion([assist]);
    }
    await _matchRef.update(ups);
  }

  // … (Your _startMatch, _startSecondHalf, _startExtraTime, etc. unchanged) …

  Future<void> _saveStats() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final metrics = <String, int>{};
    widget.matchMetrics.forEach((m, on) {
      if (on) {
        metrics['${m}A'] =
            int.tryParse(_metricCtrls['${m}A']!.text) ?? 0;
        metrics['${m}B'] =
            int.tryParse(_metricCtrls['${m}B']!.text) ?? 0;
      }
    });
    await _matchRef.update({
      'scoreA': int.tryParse(_scoreA.text) ?? 0,
      'scoreB': int.tryParse(_scoreB.text) ?? 0,
      'metrics': metrics,
    });
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stats saved')));
    setState(() => _saving = false);
  }

  Widget _scoreCol(
      String team, TextEditingController ctrl, bool isA) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(team,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 50,
            child: TextFormField(
              controller: ctrl,
              enabled: widget.isHost && !_ended,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.bold),
              decoration:
                  const InputDecoration(border: UnderlineInputBorder()),
            ),
          ),
          if (widget.isHost && !_ended) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: () => _addGoal(team, isA),
              child:
                  const Icon(Icons.add_circle, color: Colors.green),
            ),
          ],
        ]),
      ],
    );
  }
Widget _metricRow(String metric) {
  final ca = _metricCtrls['${metric}A']!;
  final cb = _metricCtrls['${metric}B']!;
  final isEditable = widget.isHost && !_ended;

  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: isEditable
          ? [
              Expanded(
                child: TextFormField(
                  controller: ca,
                  decoration: InputDecoration(labelText: metric),
                  keyboardType: TextInputType.number,
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    metric,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              Expanded(
                child: TextFormField(
                  controller: cb,
                  textAlign: TextAlign.end,
                  decoration: InputDecoration(labelText: metric),
                  keyboardType: TextInputType.number,
                ),
              ),
            ]
          : [
              Text(
                ca.text,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                metric,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              Text(
                cb.text,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
    ),
  );
}
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<
        DocumentSnapshot<Map<String, dynamic>>>(
      stream: _matchRef.snapshots(),
      builder: (ctx, snap) {
        if (!snap.hasData) {
          return const Scaffold(
              body: Center(
                  child: CircularProgressIndicator()));
        }
        final data = snap.data!.data()!;
        final teamA = data['teamA'] as String;
        final teamB = data['teamB'] as String;

        // Tie at FT?
       final tiedAtFT  = _halfState == 'secondDone'  && _scoreA.text == _scoreB.text;
       final tiedAtET  = _halfState == 'extra2Done' && _scoreA.text == _scoreB.text;

        final canPrimary = widget.isHost && !_ended && (
          _halfState == 'notStarted' ||
          (_halfState == 'secondDone' && tiedAtFT)
        );
        final canSecondary = widget.isHost && !_ended && (
          _halfState == 'firstDone' ||
          _halfState == 'extra1Done'
        );
 final canPenalties = widget.isHost  ;


 final canPickMOTM = widget.isHost ;

        // Group goal events
        final aEv =
            _goalEvents.where((e) => e['team'] == teamA).toList();
        final bEv =
            _goalEvents.where((e) => e['team'] == teamB).toList();
        final gA = <String, List<String>>{};
        for (var e in aEv) {
          gA.putIfAbsent(e['scorer'] as String, () => [])
              .add(e['time'] as String);
        }
        final gB = <String, List<String>>{};
        for (var e in bEv) {
          gB.putIfAbsent(e['scorer'] as String, () => [])
              .add(e['time'] as String);
        }

        return Scaffold(
          appBar: AppBar(
            title: Text('$teamA vs $teamB'),
            actions: [// ← show star icon only for host after FT
        if (canPickMOTM)
          IconButton(
            icon: const Icon(Icons.star, color: Colors.yellowAccent),
            tooltip: 'Select Man of the Match',
            onPressed: () => _showManOfTheMatchDialog(
    context: context,
    tournamentId: widget.tournamentId,
    teamA: teamA,
    teamB: teamB,
    matchId: widget.matchId,
  ),


          ),

              if (canPenalties)
                IconButton(
                  icon: const Icon(Icons.sports_soccer),
                  tooltip: 'Enter Penalties',
                  onPressed: () => _askPenalties(
                    teamA: teamA,
                    teamB: teamB,
                  ),
                ),
            ],
            
            
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.stretch,
                children: [
                  // Score + timer
                  Row(
                    mainAxisAlignment:
                        MainAxisAlignment.center,
                    children: [
                      _scoreCol(teamA, _scoreA, true),
                      const SizedBox(width: 24),
                      Text(_status,
                          style: const TextStyle(
                              fontWeight:
                                  FontWeight.bold)),
                      const SizedBox(width: 24),
                      _scoreCol(teamB, _scoreB, false),
                    ],
                  ),
                  const SizedBox(height: 16),                 
                  // Otherwise show goals listing                
                    Row(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                              if (gA.isNotEmpty)
                                Text('$teamA Goals',
                                    style: const TextStyle(
                                        fontWeight:
                                            FontWeight.bold)),
                              for (var kv in gA.entries)
                                Text(
                                    '${kv.key} ${kv.value.join(',')}'),
                            ])),
                        Expanded(
                            child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.end,
                                children: [
                              if (gB.isNotEmpty)
                                Text('$teamB Goals',
                                    style: const TextStyle(
                                        fontWeight:
                                            FontWeight.bold)),
                              for (var kv in gB.entries)
                                Text(
                                    '${kv.key} ${kv.value.join(',')}',
                                    textAlign:
                                        TextAlign.right),
                            ])),
                      ],
                    ),
 // If penalties done, show penalty result
                  if (_halfState == 'penaltiesDone' &&
                      _penaltyA != null &&
                      _penaltyB != null)
                    Center(
                      child: Text(
                        'Penalties: $_penaltyA – $_penaltyB',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
 if (_manOfTheMatch != null)
            Center(
              child: Text(
                'Man of the Match: $_manOfTheMatch',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.amber,
                ),
              ),
            ),
if (_winnerTeam != null)
  Center(
    child: Text(
      '🏆 Winner: $_winnerTeam',
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.green,
      ),
    ),
  ),
                  const Divider(),
                  // Metrics
                  for (var entry in widget.matchMetrics.entries)
                    if (entry.value) _metricRow(entry.key),
                ],
              ),
            ),
          ),

          bottomNavigationBar: widget.isHost && !_ended
              ? SafeArea(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                    child: Row(
                      children   : [
                        ElevatedButton.icon(
                          icon: _saving
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save, size: 20),
                          label:
                              Text(_saving ? 'Saving…' : 'Save Stats'),
                          onPressed: _saving ? null : _saveStats,
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.play_arrow),
                          label: Text(
                            _halfState == 'notStarted'
                                ? 'Start Match'
                                : (_halfState == 'secondDone' && tiedAtFT)
                                    ? 'Start ET'
                                    : 'Start',
                          ),
                          onPressed: canPrimary
                              ? () {
                                  if (_halfState == 'notStarted') {
                                    _startMatch();
                                  } else if (_halfState == 'secondDone' && tiedAtFT) {
                                    _startExtraTime();
                                  }
                                }
                              : null,
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: Text(
                            _halfState == 'firstDone'
                                ? '2nd Half'
                                : (_halfState == 'extra1Done')
                                    ? '2nd ET'
                                    : 'Next',
                          ),
                          onPressed: canSecondary
                              ? () {
                                  if (_halfState == 'firstDone') {
                                    _startSecondHalf();
                                  } else if (_halfState == 'extra1Done') {
                                    _startExtraSecondHalf();
                                  }
                                }
                              : null,
                        ),
                        const SizedBox(width: 6),
                        TextButton.icon(
                          icon: const Icon(Icons.flag, size: 20),
                          label: const Text('End Match'),
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                          onPressed: _endMatch,
                        ),
                      ],
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}