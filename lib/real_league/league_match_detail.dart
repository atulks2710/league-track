import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

class LeagueMatchDetailScreen extends StatefulWidget {
  final String tournamentId;
  final String fixtureId;
  final Map<String, dynamic> tournamentData;

  const LeagueMatchDetailScreen({
    super.key,
    required this.tournamentId,
    required this.fixtureId,
    required this.tournamentData,
  });

  @override
  State<LeagueMatchDetailScreen> createState() =>
      _LeagueMatchDetailScreenState();
}

class _LeagueMatchDetailScreenState extends State<LeagueMatchDetailScreen> {
  late final DocumentReference<Map<String, dynamic>> _fixtureRef;

  final TextEditingController _homeScoreCtrl = TextEditingController();
  final TextEditingController _awayScoreCtrl = TextEditingController();

  final FocusNode _homeScoreFocus = FocusNode();
  final FocusNode _awayScoreFocus = FocusNode();

  final Map<String, int> _homeMetrics = {};
  final Map<String, int> _awayMetrics = {};

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Timer? _ticker;
  bool isHost = false;
  bool _initialized = false;
  bool _pointsApplyTriggered = false;
  bool _busyTransition = false;

  Map<String, dynamic> _latestData = {};

  @override
  void initState() {
    super.initState();

    _fixtureRef = _db
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('fixtures')
        .doc(widget.fixtureId);

    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final creatorId = widget.tournamentData['creatorId'] as String? ?? '';
    isHost = uid.isNotEmpty && uid == creatorId;

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      _autoAdvanceIfNeeded();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _homeScoreCtrl.dispose();
    _awayScoreCtrl.dispose();
    _homeScoreFocus.dispose();
    _awayScoreFocus.dispose();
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
    }
    return 0;
  }

  String _formatMMSS(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'firstHalf':
        return '1st Half';
      case 'secondHalf':
        return '2nd Half';
      case 'halfTime':
        return 'Half Time';
      case 'fullTime':
        return 'Full Time';
      case 'notStarted':
      default:
        return 'Upcoming';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'firstHalf':
      case 'secondHalf':
        return const Color(0xFFFF1744);
      case 'halfTime':
        return const Color(0xFFFFD54F);
      case 'fullTime':
        return const Color(0xFF00E676);
      case 'notStarted':
      default:
        return const Color(0xFF8A94B8);
    }
  }

  bool _isRunning(String status) {
    return status == 'firstHalf' ||
        status == 'secondHalf' ||
        status == 'halfTime';
  }

  int _currentMatchMinute(Map<String, dynamic> data) {
    final seconds = _computeDisplayElapsed(data);
    return (seconds ~/ 60) + 1;
  }

  int _computeDisplayElapsed(Map<String, dynamic> data) {
    final status = data['matchStatus'] as String? ?? 'notStarted';
    final firstHalf = (data['firstHalfDuration'] is num)
        ? (data['firstHalfDuration'] as num).toInt()
        : 45;
    final secondHalf = (data['secondHalfDuration'] is num)
        ? (data['secondHalfDuration'] as num).toInt()
        : 45;
    final phaseTs = data['phaseStart'] as Timestamp?;
    final phaseStart = phaseTs?.toDate();
    final persisted = (data['elapsedSeconds'] is num)
        ? (data['elapsedSeconds'] as num).toInt()
        : 0;

    if (_isRunning(status) && phaseStart != null) {
      final added = DateTime.now().difference(phaseStart).inSeconds;
      final totalTarget = (firstHalf + secondHalf) * 60;
      return (persisted + added).clamp(0, totalTarget);
    }

    return persisted;
  }

  void _syncLocalState(Map<String, dynamic> data) {
    _latestData = data;

    final curHome = _toInt(data['scoreHome']);
    final curAway = _toInt(data['scoreAway']);

    if (!_homeScoreFocus.hasFocus &&
        _homeScoreCtrl.text != curHome.toString()) {
      _homeScoreCtrl.text = curHome.toString();
    }
    if (!_awayScoreFocus.hasFocus &&
        _awayScoreCtrl.text != curAway.toString()) {
      _awayScoreCtrl.text = curAway.toString();
    }

    _homeMetrics.clear();
    _homeMetrics.addAll(
      ((data['metricsHome'] as Map<String, dynamic>?) ?? {}).map(
        (key, value) => MapEntry(key, _toInt(value)),
      ),
    );

    _awayMetrics.clear();
    _awayMetrics.addAll(
      ((data['metricsAway'] as Map<String, dynamic>?) ?? {}).map(
        (key, value) => MapEntry(key, _toInt(value)),
      ),
    );

    _initialized = true;
  }

  String _teamNameForSide(Map<String, dynamic> data, String side) {
    if (side == 'home') return data['teamHome'] as String? ?? 'Home';
    return data['teamAway'] as String? ?? 'Away';
  }

  String? _teamIdForSide(Map<String, dynamic> data, String side) {
    if (side == 'home') {
      return (data['teamHomeId'] as String?) ?? (data['teamHome'] as String?);
    }
    return (data['teamAwayId'] as String?) ?? (data['teamAway'] as String?);
  }

  Future<void> _saveScoreAndMetrics() async {
    if (!isHost) return;

    try {
      await _fixtureRef.update({
        'scoreHome': _toInt(_homeScoreCtrl.text),
        'scoreAway': _toInt(_awayScoreCtrl.text),
        'metricsHome': _homeMetrics,
        'metricsAway': _awayMetrics,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Match data saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save: $e')),
      );
    }
  }

  Future<void> _promptDurations() async {
    if (!isHost) return;

    final formKey = GlobalKey<FormState>();
    final firstCtrl = TextEditingController(text: '45');
    final secondCtrl = TextEditingController(text: '45');

    try {
      final result = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return AlertDialog(
            backgroundColor: const Color(0xFF101C2C),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Start Match',
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Set half durations before kickoff.',
                    style: GoogleFonts.montserrat(color: Colors.white70),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: firstCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'First Half Duration (min)',
                      labelStyle: TextStyle(color: Colors.white70),
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n <= 0)
                          ? 'Enter a positive number'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: secondCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Second Half Duration (min)',
                      labelStyle: TextStyle(color: Colors.white70),
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n <= 0)
                          ? 'Enter a positive number'
                          : null;
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (!(formKey.currentState?.validate() ?? false)) return;

                  final firstMin = int.tryParse(firstCtrl.text.trim()) ?? 45;
                  final secondMin = int.tryParse(secondCtrl.text.trim()) ?? 45;

                  await _fixtureRef.update({
                    'matchStatus': 'firstHalf',
                    'matchStartTime': FieldValue.serverTimestamp(),
                    'phaseStart': FieldValue.serverTimestamp(),
                    'firstHalfDuration': firstMin,
                    'secondHalfDuration': secondMin,
                    'elapsedSeconds': 0,
                    'pointsProcessed': false,
                  });

                  if (!ctx.mounted) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Start'),
              ),
            ],
          );
        },
      );

      if (result == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('First half started')),
        );
      }
    } finally {
      firstCtrl.dispose();
      secondCtrl.dispose();
    }
  }

  Future<void> _startSecondHalf() async {
    if (!isHost) return;

    try {
      final snap = await _fixtureRef.get();
      final doc = snap.data() as Map<String, dynamic>? ?? {};
      final persisted = _toInt(doc['elapsedSeconds']);

      await _fixtureRef.update({
        'matchStatus': 'secondHalf',
        'phaseStart': FieldValue.serverTimestamp(),
        'elapsedSeconds': persisted,
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start second half: $e')),
      );
    }
  }

  Future<void> _finishMatch() async {
    if (!isHost) return;

    try {
      final snap = await _fixtureRef.get();
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final totalTarget = ((_toInt(data['firstHalfDuration']) +
                  _toInt(data['secondHalfDuration']))
              .clamp(1, 1000)) *
          60;

      await _fixtureRef.update({
        'matchStatus': 'fullTime',
        'phaseEnd': FieldValue.serverTimestamp(),
        'elapsedSeconds': totalTarget,
        'phaseStart': FieldValue.delete(),
      });

      await _applyFinalResultToPointsTable();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Match finished and standings updated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to finish match: $e')),
      );
    }
  }

  Future<void> _applyFinalResultToPointsTable() async {
    final snap = await _fixtureRef.get();
    if (!snap.exists) return;

    final data = snap.data() as Map<String, dynamic>? ?? {};
    if ((data['matchStatus'] as String? ?? '') != 'fullTime') return;
    if (data['pointsProcessed'] == true) return;

    final homeTeamId =
        (data['teamHomeId'] as String?) ?? (data['teamHome'] as String?);
    final awayTeamId =
        (data['teamAwayId'] as String?) ?? (data['teamAway'] as String?);

    if (homeTeamId == null || awayTeamId == null) return;

    final homeGoals = _toInt(data['scoreHome']);
    final awayGoals = _toInt(data['scoreAway']);

    await Future.wait([
      _ensureTeamDoc(
        widget.tournamentId,
        homeTeamId,
        data['teamHome'] as String? ?? homeTeamId,
      ),
      _ensureTeamDoc(
        widget.tournamentId,
        awayTeamId,
        data['teamAway'] as String? ?? awayTeamId,
      ),
    ]);

    int homePts = 0;
    int awayPts = 0;
    int homeW = 0;
    int awayW = 0;
    int homeD = 0;
    int awayD = 0;
    int homeL = 0;
    int awayL = 0;

    if (homeGoals > awayGoals) {
      homePts = 3;
      homeW = 1;
      awayL = 1;
    } else if (homeGoals < awayGoals) {
      awayPts = 3;
      awayW = 1;
      homeL = 1;
    } else {
      homePts = 1;
      awayPts = 1;
      homeD = 1;
      awayD = 1;
    }

    await Future.wait([
      _applyDeltas(
        tournId: widget.tournamentId,
        teamId: homeTeamId,
        matchesPlayedDelta: 1,
        winsDelta: homeW,
        drawsDelta: homeD,
        lossesDelta: homeL,
        goalsForDelta: homeGoals,
        goalsAgainstDelta: awayGoals,
        pointsDelta: homePts,
        teamNameForMerge: data['teamHome'] as String?,
      ),
      _applyDeltas(
        tournId: widget.tournamentId,
        teamId: awayTeamId,
        matchesPlayedDelta: 1,
        winsDelta: awayW,
        drawsDelta: awayD,
        lossesDelta: awayL,
        goalsForDelta: awayGoals,
        goalsAgainstDelta: homeGoals,
        pointsDelta: awayPts,
        teamNameForMerge: data['teamAway'] as String?,
      ),
    ]);

    await _fixtureRef.update({'pointsProcessed': true});
  }

  Future<void> _ensureTeamDoc(
    String tournId,
    String teamId,
    String teamName,
  ) async {
    final ref = _db
        .collection('tournaments')
        .doc(tournId)
        .collection('pointsTable')
        .doc(teamId);

    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'teamName': teamName,
        'matchesPlayed': 0,
        'wins': 0,
        'draws': 0,
        'losses': 0,
        'goalsFor': 0,
        'goalsAgainst': 0,
        'points': 0,
      });
    }
  }

  Future<void> _applyDeltas({
    required String tournId,
    required String teamId,
    required int matchesPlayedDelta,
    required int winsDelta,
    required int drawsDelta,
    required int lossesDelta,
    required int goalsForDelta,
    required int goalsAgainstDelta,
    required int pointsDelta,
    String? teamNameForMerge,
  }) async {
    final ref = _db
        .collection('tournaments')
        .doc(tournId)
        .collection('pointsTable')
        .doc(teamId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        tx.set(ref, {
          'teamName': teamNameForMerge ?? teamId,
          'matchesPlayed': matchesPlayedDelta,
          'wins': winsDelta,
          'draws': drawsDelta,
          'losses': lossesDelta,
          'goalsFor': goalsForDelta,
          'goalsAgainst': goalsAgainstDelta,
          'points': pointsDelta,
        });
        return;
      }

      tx.update(ref, {
        'matchesPlayed': FieldValue.increment(matchesPlayedDelta),
        'wins': FieldValue.increment(winsDelta),
        'draws': FieldValue.increment(drawsDelta),
        'losses': FieldValue.increment(lossesDelta),
        'goalsFor': FieldValue.increment(goalsForDelta),
        'goalsAgainst': FieldValue.increment(goalsAgainstDelta),
        'points': FieldValue.increment(pointsDelta),
      });
    });
  }

  Future<List<_TeamPlayerChoice>> _loadPlayersForTeam(
    String teamId, {
    String? fallbackTeamName,
  }) async {
    final joinedRef = _db
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('joinedTeams')
        .doc(teamId);

    DocumentSnapshot<Map<String, dynamic>> snap = await joinedRef.get();

    if (!snap.exists && fallbackTeamName != null) {
      final q = await _db
          .collection('tournaments')
          .doc(widget.tournamentId)
          .collection('joinedTeams')
          .where('teamName', isEqualTo: fallbackTeamName)
          .limit(1)
          .get();

      if (q.docs.isNotEmpty) {
        snap = q.docs.first;
      }
    }

    if (!snap.exists) return [];

    final data = snap.data() ?? {};
    final rawPlayers = data['players'] as List<dynamic>? ?? [];

    final players = <_TeamPlayerChoice>[];
    for (var i = 0; i < rawPlayers.length; i++) {
      final raw = rawPlayers[i];
      if (raw is Map<String, dynamic>) {
        players.add(
          _TeamPlayerChoice(
            index: i,
            name: raw['name']?.toString() ?? 'Player ${i + 1}',
          ),
        );
      } else if (raw is Map) {
        final map = Map<String, dynamic>.from(raw.cast());
        players.add(
          _TeamPlayerChoice(
            index: i,
            name: map['name']?.toString() ?? 'Player ${i + 1}',
          ),
        );
      } else {
        players.add(
          _TeamPlayerChoice(index: i, name: 'Player ${i + 1}'),
        );
      }
    }

    return players;
  }

  Future<void> _incrementPlayerStat({
    required String tournId,
    required String teamId,
    required int playerIndex,
    required String field,
    int incrementBy = 1,
  }) async {
    final ref = _db
        .collection('tournaments')
        .doc(tournId)
        .collection('joinedTeams')
        .doc(teamId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);

      if (!snap.exists) {
        tx.set(ref, {'players': []}, SetOptions(merge: true));
        return;
      }

      final data = snap.data() as Map<String, dynamic>? ?? {};
      final rawPlayers = (data['players'] as List<dynamic>?) ?? [];

      final players = <Map<String, dynamic>>[];
      for (final p in rawPlayers) {
        if (p is Map<String, dynamic>) {
          players.add(Map<String, dynamic>.from(p));
        } else if (p is Map) {
          players.add(Map<String, dynamic>.from(p.cast()));
        } else {
          players.add(<String, dynamic>{});
        }
      }

      if (playerIndex < 0 || playerIndex >= players.length) return;

      final player = players[playerIndex];
      final curRaw = player[field];
      int cur = 0;
      if (curRaw is int) {
        cur = curRaw;
      } else if (curRaw is num) {
        cur = curRaw.toInt();
      } else if (curRaw is String) {
        cur = int.tryParse(curRaw) ??
            (double.tryParse(curRaw)?.toInt() ?? 0);
      }

      player[field] = cur + incrementBy;
      players[playerIndex] = player;

      tx.update(ref, {'players': players});
    });
  }

  Future<_GoalPickResult?> _showGoalPickerDialog({
    required String teamName,
    required List<_TeamPlayerChoice> players,
    required int defaultMinute,
  }) async {
    if (players.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No players found in this team')),
        );
      }
      return null;
    }

    final minuteCtrl = TextEditingController(text: defaultMinute.toString());
    int? scorerIndex;
    int? assistIndex;

    try {
      return await showDialog<_GoalPickResult>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setLocal) {
              return AlertDialog(
                backgroundColor: const Color(0xFF101C2C),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: Text(
                  'Add Goal — $teamName',
                  style: GoogleFonts.montserrat(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<int>(
                        value: scorerIndex,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF101C2C),
                        decoration: const InputDecoration(
                          labelText: 'Scorer',
                          labelStyle: TextStyle(color: Colors.white70),
                          border: OutlineInputBorder(),
                        ),
                        style: const TextStyle(color: Colors.white),
                        items: players
                            .map(
                              (p) => DropdownMenuItem<int>(
                                value: p.index,
                                child: Text(p.name),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setLocal(() => scorerIndex = v),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int?>(
                        value: assistIndex,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF101C2C),
                        decoration: const InputDecoration(
                          labelText: 'Assist (optional)',
                          labelStyle: TextStyle(color: Colors.white70),
                          border: OutlineInputBorder(),
                        ),
                        style: const TextStyle(color: Colors.white),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...players.map(
                            (p) => DropdownMenuItem<int?>(
                              value: p.index,
                              child: Text(p.name),
                            ),
                          ),
                        ],
                        onChanged: (v) => setLocal(() => assistIndex = v),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: minuteCtrl,
                        style: const TextStyle(color: Colors.white),
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Minute',
                          labelStyle: TextStyle(color: Colors.white70),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, null),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      if (scorerIndex == null) return;

                      final scorer = players.firstWhere(
                        (p) => p.index == scorerIndex,
                      );
                      final assist = assistIndex == null
                          ? null
                          : players.where((p) => p.index == assistIndex).toList();

                      Navigator.pop(
                        ctx,
                        _GoalPickResult(
                          scorerIndex: scorer.index,
                          scorerName: scorer.name,
                          assistIndex: assist?.isNotEmpty == true
                              ? assist!.first.index
                              : null,
                          assistName: assist?.isNotEmpty == true
                              ? assist!.first.name
                              : null,
                          minute: int.tryParse(minuteCtrl.text.trim()) ??
                              defaultMinute,
                        ),
                      );
                    },
                    child: const Text('Save'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      minuteCtrl.dispose();
    }
  }

  Future<void> _addGoalForSide(String side) async {
    if (!isHost) return;

    final snap = await _fixtureRef.get();
    final data = snap.data() as Map<String, dynamic>? ?? {};
    final teamId = _teamIdForSide(data, side);
    final teamName = _teamNameForSide(data, side);

    if (teamId == null) return;

    final players = await _loadPlayersForTeam(
      teamId,
      fallbackTeamName: teamName,
    );

    final result = await _showGoalPickerDialog(
      teamName: teamName,
      players: players,
      defaultMinute: _currentMatchMinute(data),
    );

    if (result == null) return;

    try {
      await _fixtureRef.update({
        side == 'home' ? 'scoreHome' : 'scoreAway': FieldValue.increment(1),
      });

      await _incrementPlayerStat(
        tournId: widget.tournamentId,
        teamId: teamId,
        playerIndex: result.scorerIndex,
        field: 'goals',
        incrementBy: 1,
      );

      if (result.assistIndex != null) {
        await _incrementPlayerStat(
          tournId: widget.tournamentId,
          teamId: teamId,
          playerIndex: result.assistIndex!,
          field: 'assists',
          incrementBy: 1,
        );
      }

      await _fixtureRef.collection('goals').add({
        'teamId': teamId,
        'teamName': teamName,
        'scorerName': result.scorerName,
        'scorerIndex': result.scorerIndex,
        'assistName': result.assistName,
        'assistIndex': result.assistIndex,
        'timestamp': FieldValue.serverTimestamp(),
        'matchMinute': result.minute,
        'type': 'goal',
        'side': side,
      });

      if (!mounted) return;
      setState(() {
        final cur = side == 'home'
            ? _toInt(_homeScoreCtrl.text)
            : _toInt(_awayScoreCtrl.text);
        if (side == 'home') {
          _homeScoreCtrl.text = (cur + 1).toString();
        } else {
          _awayScoreCtrl.text = (cur + 1).toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to add goal: $e')),
      );
    }
  }

  Future<void> _incrementMetric({
    required bool homeSide,
    required String key,
  }) async {
    if (!isHost) return;

    final field = homeSide ? 'metricsHome.$key' : 'metricsAway.$key';

    try {
      await _fixtureRef.update({
        field: FieldValue.increment(1),
      });

      if (!mounted) return;
      setState(() {
        if (homeSide) {
          _homeMetrics[key] = (_homeMetrics[key] ?? 0) + 1;
        } else {
          _awayMetrics[key] = (_awayMetrics[key] ?? 0) + 1;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update $key: $e')),
      );
    }
  }

  void _autoAdvanceIfNeeded() {
    if (!isHost || _busyTransition || _latestData.isEmpty) return;

    final status = _latestData['matchStatus'] as String? ?? 'notStarted';
    final firstMin = _toInt(_latestData['firstHalfDuration']);
    final secondMin = _toInt(_latestData['secondHalfDuration']);
    final phaseTs = _latestData['phaseStart'] as Timestamp?;
    final phaseStart = phaseTs?.toDate();
    final persisted = _toInt(_latestData['elapsedSeconds']);
    if (phaseStart == null) return;

    if (!_isRunning(status)) return;

    final added = DateTime.now().difference(phaseStart).inSeconds;
    final currentElapsed = persisted + added;

    final firstTarget = firstMin * 60;
    final totalTarget = (firstMin + secondMin) * 60;

    if (status == 'firstHalf' && currentElapsed >= firstTarget) {
      _busyTransition = true;
      _fixtureRef.update({
        'matchStatus': 'halfTime',
        'elapsedSeconds': firstTarget,
        'phaseStart': FieldValue.delete(),
      }).whenComplete(() {
        _busyTransition = false;
      });
    } else if (status == 'secondHalf' && currentElapsed >= totalTarget) {
      _busyTransition = true;
      _fixtureRef.update({
        'matchStatus': 'fullTime',
        'elapsedSeconds': totalTarget,
        'phaseStart': FieldValue.delete(),
      }).whenComplete(() async {
        _busyTransition = false;
        await _applyFinalResultToPointsTable();
      });
    }
  }

  List<Map<String, dynamic>> _goalsForSide(
    List<Map<String, dynamic>> goals,
    String side,
  ) {
    return goals.where((g) => g['side']?.toString() == side).toList();
  }

  Widget _buildTeamScoreBlock({
    required String teamName,
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool homeSide,
    required bool editable,
    required Color accent,
    required VoidCallback onAddGoal,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Column(
          crossAxisAlignment:
              homeSide ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisAlignment:
                  homeSide ? MainAxisAlignment.start : MainAxisAlignment.end,
              children: [
                if (homeSide && editable) ...[
                  _plusButton(onPressed: onAddGoal),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    teamName,
                    textAlign: homeSide ? TextAlign.left : TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.bebasNeue(
                      fontSize: 24,
                      height: 0.95,
                      color: Colors.white,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                if (!homeSide && editable) ...[
                  const SizedBox(width: 8),
                  _plusButton(onPressed: onAddGoal),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: homeSide ? Alignment.centerLeft : Alignment.centerRight,
              child: SizedBox(
                width: 92,
                child: TextFormField(
                  focusNode: focusNode,
                  controller: controller,
                  enabled: editable,
                  readOnly: !editable,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: GoogleFonts.bebasNeue(
                    fontSize: 30,
                    height: 1.0,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.08),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              editable ? 'Tap + or edit' : 'Score',
              style: GoogleFonts.montserrat(
                fontSize: 11,
                color: Colors.white54,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plusButton({required VoidCallback onPressed}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onPressed,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFF00E5FF).withOpacity(0.16),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.24)),
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  Widget _buildMetricRow({
    required String metricKey,
    required String label,
    required int homeVal,
    required int awayVal,
    required bool editable,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 78,
              child: Row(
                children: [
                  if (editable)
                    _miniMetricButton(
                      onPressed: () => _incrementMetric(
                        homeSide: true,
                        key: metricKey,
                      ),
                    ),
                  if (editable) const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$homeVal',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.montserrat(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: GoogleFonts.montserrat(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 78,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$awayVal',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.montserrat(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (editable) const SizedBox(width: 8),
                  if (editable)
                    _miniMetricButton(
                      onPressed: () => _incrementMetric(
                        homeSide: false,
                        key: metricKey,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniMetricButton({required VoidCallback onPressed}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onPressed,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 18),
        ),
      ),
    );
  }

  Widget _buildGoalsCard(List<Map<String, dynamic>> goals) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.96),
            const Color(0xFF0B1624).withOpacity(0.96),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 5,
                height: 22,
                decoration: BoxDecoration(
                  color: const Color(0xFF00E5FF),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Match Timeline',
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (goals.isEmpty)
            Text(
              'No goals yet.',
              style: GoogleFonts.montserrat(
                color: Colors.white70,
                fontStyle: FontStyle.italic,
              ),
            )
          else
            Column(
              children: List.generate(goals.length, (index) {
                final g = goals[index];
                final name = g['scorerName']?.toString() ??
                    g['playerName']?.toString() ??
                    'Goal';
                final assist = g['assistName']?.toString() ?? '';
                final min = _toInt(g['matchMinute']);
                final side = g['side']?.toString() ?? '';
                final isHome = side == 'home';

                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index == goals.length - 1 ? 0 : 10,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isHome
                          ? const Color(0xFF00E5FF).withOpacity(0.08)
                          : const Color(0xFFFFD54F).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.05),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.sports_soccer,
                          size: 18,
                          color: isHome
                              ? const Color(0xFF00E5FF)
                              : const Color(0xFFFFD54F),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$name ${min > 0 ? "$min'" : ""}',
                                style: GoogleFonts.montserrat(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              if (assist.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Assist: $assist',
                                    style: GoogleFonts.montserrat(
                                      fontSize: 11.5,
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isHome ? 'Home' : 'Away',
                            style: GoogleFonts.montserrat(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildMetricsCard(
    Map<String, dynamic> metricsConfig,
    bool editable,
  ) {
    final enabledKeys =
        metricsConfig.keys.where((k) => metricsConfig[k] == true).toList();

    if (enabledKeys.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF101C2C).withOpacity(0.96),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Text(
          'No stats enabled for this tournament.',
          style: GoogleFonts.montserrat(
            color: Colors.white70,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2C).withOpacity(0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 5,
                height: 22,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD54F),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Match Metrics',
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...enabledKeys.map((metricKey) {
            final label = metricKey.isEmpty
                ? metricKey
                : '${metricKey[0].toUpperCase()}${metricKey.substring(1)}';
            final homeVal = _homeMetrics[metricKey] ?? 0;
            final awayVal = _awayMetrics[metricKey] ?? 0;

            return _buildMetricRow(
              metricKey: metricKey,
              label: label,
              homeVal: homeVal,
              awayVal: awayVal,
              editable: editable,
            );
          }),
        ],
      ),
    );
  }
Widget _buildTopHeader(
  Map<String, dynamic> data,
  List<Map<String, dynamic>> goals,
) {
  final status = data['matchStatus'] as String? ?? 'notStarted';
  final round = (data['round'] is num) ? (data['round'] as num).toInt() : 0;
  final home = data['teamHome'] as String? ?? 'Home';
  final away = data['teamAway'] as String? ?? 'Away';
  final homeScore = _toInt(data['scoreHome']);
  final awayScore = _toInt(data['scoreAway']);

  final location = [
    widget.tournamentData['district'],
    widget.tournamentData['state'],
  ]
      .where((e) => e != null && e.toString().trim().isNotEmpty)
      .map((e) => e.toString())
      .join(', ');

  final isRunning = _isRunning(status);
  final elapsed = _computeDisplayElapsed(data);

  final firstHalf = _toInt(data['firstHalfDuration']) > 0
      ? _toInt(data['firstHalfDuration'])
      : 45;
  final secondHalf = _toInt(data['secondHalfDuration']) > 0
      ? _toInt(data['secondHalfDuration'])
      : 45;

  final firstTarget = firstHalf * 60;
  final totalTarget = (firstHalf + secondHalf) * 60;

  String timerLabel;
  if (status == 'notStarted') {
    timerLabel = 'VS';
  } else if (status == 'halfTime') {
    timerLabel = 'Half Time';
  } else if (status == 'fullTime') {
    timerLabel = 'Full Time';
  } else if (status == 'firstHalf' || status == 'secondHalf') {
    timerLabel = _formatMMSS(elapsed);
  } else {
    timerLabel = '--:--';
  }

  Color statusColor = _statusColor(status);
  String statusText = _statusLabel(status);

  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      gradient: LinearGradient(
        colors: [
          const Color(0xFF101C2C).withValues(alpha: 0.96),
          const Color(0xFF0B1624).withValues(alpha: 0.96),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.08),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.30),
          blurRadius: 24,
          offset: const Offset(0, 12),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        children: [
          Positioned(
            top: -35,
            right: -35,
            child: _GlowBlob(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
              size: 120,
            ),
          ),
          Positioned(
            left: -35,
            bottom: -35,
            child: _GlowBlob(
              color: const Color(0xFFFFD54F).withValues(alpha: 0.10),
              size: 120,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.maybePop(context),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFF00E5FF).withValues(alpha: 0.32),
                          const Color(0xFF00E5FF).withValues(alpha: 0.08),
                        ],
                      ),
                      border: Border.all(
                        color: const Color(0xFF00E5FF).withValues(alpha: 0.18),
                      ),
                    ),
                    child: const Icon(
                      Icons.emoji_events_outlined,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'League Match',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.bebasNeue(
                            fontSize: 34,
                            height: 0.95,
                            letterSpacing: 1.4,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          location.isEmpty ? 'League Tournament' : location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.montserrat(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Text(
                      statusText,
                      style: GoogleFonts.montserrat(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _HeaderPill(
                    icon: Icons.groups_rounded,
                    label: '$round Matchday',
                    color: const Color(0xFF00E5FF),
                  ),
                  const SizedBox(width: 8),
                  _HeaderPill(
                    icon: Icons.circle,
                    label: isRunning ? 'Live' : 'Ready',
                    color: statusColor,
                  ),
                  const SizedBox(width: 8),
                  _HeaderPill(
                    icon: Icons.schedule,
                    label: timerLabel,
                    color: const Color(0xFFFFD54F),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0.88, end: 1.0),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeInOut,
                      builder: (context, value, child) {
                        return Transform.scale(
                          scale: isRunning ? value : 1.0,
                          child: child,
                        );
                      },
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isRunning
                              ? statusColor
                              : const Color(0xFF00E676),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: (isRunning
                                      ? statusColor
                                      : const Color(0xFF00E676))
                                  .withValues(alpha: 0.28),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isRunning
                            ? 'Live fixtures are moving in real time'
                            : status == 'fullTime'
                                ? 'The match is complete'
                                : 'Tap start to begin the match',
                        style: GoogleFonts.montserrat(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _buildTeamScoreBlock(
                    teamName: home,
                    controller: _homeScoreCtrl,
                    focusNode: _homeScoreFocus,
                    homeSide: true,
                    editable: isHost && status != 'fullTime',
                    accent: const Color(0xFF00E5FF),
                    onAddGoal: () => _addGoalForSide('home'),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 126,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          status == 'notStarted'
                              ? 'VS'
                              : status == 'halfTime'
                                  ? 'HALF TIME'
                                  : status == 'fullTime'
                                      ? 'FULL TIME'
                                      : 'LIVE',
                          style: GoogleFonts.montserrat(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          timerLabel,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.bebasNeue(
                            fontSize: 26,
                            height: 1.0,
                            color: Colors.white,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          status == 'notStarted'
                              ? 'Press start'
                              : status == 'halfTime'
                                  ? 'Break'
                                  : status == 'fullTime'
                                      ? 'Done'
                                      : 'Match running',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.montserrat(
                            color: Colors.white70,
                            fontSize: 11.5,
                            height: 1.25,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: status == 'notStarted'
                                ? 0.0
                                : status == 'halfTime'
                                    ? (firstTarget == 0
                                        ? 1.0
                                        : (elapsed / firstTarget)
                                            .clamp(0.0, 1.0))
                                    : status == 'fullTime'
                                        ? 1.0
                                        : (totalTarget == 0
                                            ? 0.0
                                            : (elapsed / totalTarget)
                                                .clamp(0.0, 1.0)),
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF00E5FF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _buildTeamScoreBlock(
                    teamName: away,
                    controller: _awayScoreCtrl,
                    focusNode: _awayScoreFocus,
                    homeSide: false,
                    editable: isHost && status != 'fullTime',
                    accent: const Color(0xFFFFD54F),
                    onAddGoal: () => _addGoalForSide('away'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      homeScore.toString(),
                      textAlign: TextAlign.left,
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '$homeScore - $awayScore',
                    style: GoogleFonts.bebasNeue(
                      color: Colors.white,
                      fontSize: 24,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      awayScore.toString(),
                      textAlign: TextAlign.right,
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

  Widget _buildBottomBar(Map<String, dynamic> data) {
    final status = data['matchStatus'] as String? ?? 'notStarted';

    if (!isHost) return const SizedBox.shrink();

    Widget startButton;
    if (status == 'notStarted') {
      startButton = ElevatedButton.icon(
        onPressed: _promptDurations,
        icon: const Icon(Icons.play_arrow_rounded),
        label: const Text('Start Match'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF00E5FF),
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    } else if (status == 'halfTime') {
      startButton = ElevatedButton.icon(
        onPressed: _startSecondHalf,
        icon: const Icon(Icons.skip_next_rounded),
        label: const Text('Start 2nd Half'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF00E5FF),
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    } else if (status == 'firstHalf' || status == 'secondHalf') {
      startButton = ElevatedButton.icon(
        onPressed: _finishMatch,
        icon: const Icon(Icons.flag_rounded),
        label: const Text('Finish Match'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFFFD54F),
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    } else {
      startButton = ElevatedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('Match Finished'),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    }

    return SafeArea(
      minimum: const EdgeInsets.all(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1624).withOpacity(0.98),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _saveScoreAndMetrics,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save Stats'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.08),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  side: BorderSide(color: Colors.white.withOpacity(0.08)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: startButton),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metricsConfig =
        widget.tournamentData['tournamentMetrics'] as Map<String, dynamic>? ??
            {};

    return Scaffold(
      backgroundColor: const Color(0xFF07111F),
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        backgroundColor: const Color(0xFF07111F),
        surfaceTintColor: const Color(0xFF07111F),
        foregroundColor: Colors.white,
        title: Text(
          'Match Details',
          style: GoogleFonts.montserrat(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _fixtureRef.snapshots(),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snap.hasData || !snap.data!.exists) {
            return const Center(child: Text('Match not found'));
          }

          final data = snap.data!.data()!;

          _syncLocalState(data);

          final status = data['matchStatus'] as String? ?? 'notStarted';
          final processed = data['pointsProcessed'] == true;

          if (status == 'fullTime' &&
              !processed &&
              !_pointsApplyTriggered) {
            _pointsApplyTriggered = true;
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              try {
                await _applyFinalResultToPointsTable();
              } catch (_) {
                _pointsApplyTriggered = false;
              }
            });
          }

          final goalsStream = _fixtureRef
              .collection('goals')
              .orderBy('timestamp')
              .snapshots();

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: goalsStream,
            builder: (ctx, goalsSnap) {
              final goalDocs = goalsSnap.data?.docs ?? [];
              final goals = goalDocs.map((d) => d.data()).toList();

              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildTopHeader(data, goals),
                          const SizedBox(height: 14),
                          _buildGoalsCard(goals),
                          _buildMetricsCard(
                            metricsConfig,
                            isHost && status != 'fullTime',
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildBottomBar(data),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _GoalPickResult {
  final int scorerIndex;
  final String scorerName;
  final int? assistIndex;
  final String? assistName;
  final int minute;

  _GoalPickResult({
    required this.scorerIndex,
    required this.scorerName,
    required this.assistIndex,
    required this.assistName,
    required this.minute,
  });
}

class _TeamPlayerChoice {
  final int index;
  final String name;

  _TeamPlayerChoice({
    required this.index,
    required this.name,
  });
}

class _GlowBlob extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowBlob({
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color,
            blurRadius: 80,
            spreadRadius: 28,
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _HeaderPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}