// File: lib/screens/groupmatchdetailscreen/groupmatchdetailscreen.dart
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
  bool get _isHost {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid != null && uid == widget.creatorId;
  }

  final Map<String, TextEditingController> _homeCtrls = {};
  final Map<String, TextEditingController> _awayCtrls = {};
  late final TextEditingController _homeScoreCtrl;
  late final TextEditingController _awayScoreCtrl;

  DocumentReference<Map<String, dynamic>> get _matchRef =>
      FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('groupMatches')
          .doc(widget.matchId);

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _matchStream;

  String _status = 'notStarted';
  DateTime? _phaseStart;
  int _firstHalfMin = 45;
  int _secondHalfMin = 45;
  int _persistedElapsed = 0;

  Timer? _uiTick;
  int _lastPersistWriteEpoch = 0;
  static const int _persistIntervalSeconds = 5;

  bool _saving = false;

  @override
  void initState() {
    super.initState();

    String _safeScore(dynamic v) {
      if (v == null) return '0';
      return v.toString();
    }

    final scoreMap = (widget.matchData['score'] as Map<String, dynamic>?) ?? {};
    _homeScoreCtrl = TextEditingController(text: _safeScore(scoreMap['home']));
    _awayScoreCtrl = TextEditingController(text: _safeScore(scoreMap['away']));

    widget.tournamentMetrics.forEach((metric, enabled) {
      if (enabled == true) {
        final existing = (widget.matchData['metrics'] as Map<String, dynamic>?)?[metric] as Map<String, dynamic>? ?? {};
        _homeCtrls[metric] = TextEditingController(text: existing['home']?.toString() ?? '');
        _awayCtrls[metric] = TextEditingController(text: existing['away']?.toString() ?? '');
      }
    });

    _matchStream = _matchRef.snapshots();

    // UI tick: synchronous setState only; persistence handled separately
    _uiTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {}); // update elapsed display
      _maybePersistElapsed(); // fire-and-forget
    });
  }

  @override
  void dispose() {
    _uiTick?.cancel();
    for (final c in _homeCtrls.values) c.dispose();
    for (final c in _awayCtrls.values) c.dispose();
    _homeScoreCtrl.dispose();
    _awayScoreCtrl.dispose();
    super.dispose();
  }

  String _formatMMSS(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  int _currentElapsedSeconds() {
    if (_status != 'firstHalf' && _status != 'secondHalf' && _status != 'halfTime') {
      return _persistedElapsed;
    }
    if (_phaseStart == null) return _persistedElapsed;
    final added = DateTime.now().difference(_phaseStart!).inSeconds;
    final maxSeconds = (_firstHalfMin + _secondHalfMin) * 60;
    return (_persistedElapsed + added).clamp(0, maxSeconds);
  }

  void _maybePersistElapsed() {
    if (!_isHost) return;
    final nowEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (nowEpoch - _lastPersistWriteEpoch < _persistIntervalSeconds) return;
    _lastPersistWriteEpoch = nowEpoch;
    final elapsed = _currentElapsedSeconds();
    _persistElapsedAndHandleTransitions(elapsed);
  }

  Future<void> _persistElapsedAndHandleTransitions(int elapsedNow) async {
    try {
      await _matchRef.set({'elapsedSeconds': elapsedNow}, SetOptions(merge: true));
    } catch (_) {
      // ignore
    }

    try {
      final snap = await _matchRef.get();
      if (!snap.exists) return;
      final data = snap.data() ?? {};
      final status = (data['matchStatus'] as String?) ?? 'notStarted';
      final firstMin = (data['firstHalfDuration'] is num) ? (data['firstHalfDuration'] as num).toInt() : _firstHalfMin;
      final secondMin = (data['secondHalfDuration'] is num) ? (data['secondHalfDuration'] as num).toInt() : _secondHalfMin;
      final firstTarget = firstMin * 60;
      final totalTarget = (firstMin + secondMin) * 60;

      if (status == 'firstHalf' && elapsedNow >= firstTarget) {
        await _matchRef.set({
          'matchStatus': 'halfTime',
          'elapsedSeconds': firstTarget,
          'phaseStart': FieldValue.delete(),
        }, SetOptions(merge: true));
      } else if (status == 'secondHalf' && elapsedNow >= totalTarget) {
        await _matchRef.set({
          'matchStatus': 'fullTime',
          'elapsedSeconds': totalTarget,
          'phaseEnd': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {
      // ignore
    }
  }

  // IMPORTANT: do not call setState inside dialog before popping
  Future<Map<String, int>?> _promptDurationsDialog() async {
    if (!_isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only the tournament host can start the match')));
      });
      return null;
    }

    final formKey = GlobalKey<FormState>();
    final firstCtrl = TextEditingController();
    final secondCtrl = TextEditingController();

    final result = await showDialog<Map<String, int>?>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(builder: (innerCtx, setState2) {
          return AlertDialog(
            title: const Text('Set Half Durations (minutes)'),
            content: SingleChildScrollView(
              child: Form(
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
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(dialogCtx).pop(null), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  // Validate and pop immediately; do NOT call setState inside the dialog before pop.
                  if (!formKey.currentState!.validate()) return;
                  final f = int.parse(firstCtrl.text.trim());
                  final s = int.parse(secondCtrl.text.trim());
                  Navigator.of(dialogCtx).pop({'first': f, 'second': s});
                },
                child: const Text('Confirm'),
              ),
            ],
          );
        });
      },
    );

    firstCtrl.dispose();
    secondCtrl.dispose();
    return result;
  }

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
        'elapsedSeconds': 0,
      }, SetOptions(merge: true));

      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('First half started')));
      });
    } on FirebaseException catch (fe) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = fe.code == 'permission-denied' ? 'Permission denied: you cannot start this match' : 'Failed to start match: ${fe.message}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      });
    } catch (e) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to start match: $e')));
      });
    }
  }

  Future<void> _startSecondHalfAction() async {
    if (!_isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only the tournament host can start the second half')));
      });
      return;
    }

    try {
      await _matchRef.set({
        'matchStatus': 'secondHalf',
        'phaseStart': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Second half started')));
      });
    } on FirebaseException catch (fe) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = fe.code == 'permission-denied' ? 'Permission denied: you cannot start the second half' : 'Failed to start 2nd half: ${fe.message}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      });
    } catch (e) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to start 2nd half: $e')));
      });
    }
  }

  Future<void> _finishMatchAction() async {
    if (!_isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only the tournament host can finish the match')));
      });
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Finish Match'),
        content: const Text('Mark this match as full time?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(dctx).pop(true), child: const Text('Confirm')),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await _matchRef.set({'matchStatus': 'fullTime', 'phaseEnd': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Match finished')));
      });
    } on FirebaseException catch (fe) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = fe.code == 'permission-denied' ? 'Permission denied: cannot finish match' : 'Failed to finish match: ${fe.message}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      });
    } catch (e) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to finish match: $e')));
      });
    }
  }

  Future<List<String>> _loadPlayersForTeam(String teamId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('joinedTeams')
          .doc(teamId)
          .get();
      if (!doc.exists) return [];
      final data = doc.data() as Map<String, dynamic>? ?? {};
      final raw = (data['players'] as List<dynamic>?) ?? [];
      final names = raw.map<String>((e) {
        if (e is Map<String, dynamic>) return (e['name'] ?? e['playerName'] ?? 'Unknown').toString();
        return e.toString();
      }).toList();
      return names;
    } catch (e) {
      debugPrint('Failed to load players for team $teamId: $e');
      return [];
    }
  }

  Future<void> _showPlayersPickerAndAddGoal({required bool isHome, required String teamId}) async {
    if (!_isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only the tournament host can add goals')));
      });
      return;
    }

    final players = await _loadPlayersForTeam(teamId);
    if (!mounted) return;

    if (players.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No players found for this team')));
      });
      return;
    }

    final selected = await showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.6,
            child: Column(
              children: [
                AppBar(
                  automaticallyImplyLeading: false,
                  title: Text(isHome ? 'Select Home Scorer' : 'Select Away Scorer'),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancel', style: TextStyle(color: Colors.white))),
                  ],
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: players.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (c, i) {
                      final name = players[i];
                      return ListTile(
                        title: Text(name),
                        onTap: () => Navigator.of(ctx).pop(i),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null) return;
    final scorerName = players[selected];
    await _addGoalForPlayer(isHome: isHome, teamId: teamId, playerName: scorerName);
  }

  String _playerStatDocId(String teamId, String playerName) {
    final slug = playerName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
    return '${teamId}_$slug';
  }

  Future<void> _incrementPlayerStat({required String teamId, required String playerName, int goalsDelta = 0, int assistsDelta = 0}) async {
    final docId = _playerStatDocId(teamId, playerName);
    final ref = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('playerStats')
        .doc(docId);

    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists) {
          tx.set(ref, {
            'teamId': teamId,
            'playerName': playerName,
            'goals': goalsDelta,
            'assists': assistsDelta,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          final data = snap.data() ?? {};
          final curGoals = (data['goals'] is num) ? (data['goals'] as num).toInt() : int.tryParse('${data['goals']}') ?? 0;
          final curAssists = (data['assists'] is num) ? (data['assists'] as num).toInt() : int.tryParse('${data['assists']}') ?? 0;
          tx.update(ref, {
            'goals': curGoals + goalsDelta,
            'assists': curAssists + assistsDelta,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (e) {
      debugPrint('Failed to increment player stat: $e');
    }
  }

  Future<void> _addGoalForPlayer({required bool isHome, required String teamId, required String playerName}) async {
    if (!_isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only the tournament host can add goals')));
      });
      return;
    }

    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(_matchRef);
        final data = snap.data() ?? {};
        final score = (data['score'] as Map<String, dynamic>?) ?? {'home': 0, 'away': 0};
        final currentHome = (score['home'] is num) ? (score['home'] as num).toInt() : int.tryParse('${score['home']}') ?? 0;
        final currentAway = (score['away'] is num) ? (score['away'] as num).toInt() : int.tryParse('${score['away']}') ?? 0;
        final newHome = currentHome + (isHome ? 1 : 0);
        final newAway = currentAway + (isHome ? 0 : 1);
        tx.update(_matchRef, {'score.home': newHome, 'score.away': newAway});
      });

      final displayElapsed = _currentElapsedSeconds();
      final minute = (displayElapsed ~/ 60) + 1;
      final display = "${minute}' $playerName";
      await _matchRef.collection('goals').add({
        'scorer': playerName,
        'assist': null,
        'teamIsHome': isHome,
        'minute': minute,
        'display': display,
        'timestamp': FieldValue.serverTimestamp(),
      });

      await _incrementPlayerStat(teamId: teamId, playerName: playerName, goalsDelta: 1);

      if (mounted) {
        setState(() {
          final prevHome = int.tryParse(_homeScoreCtrl.text) ?? 0;
          final prevAway = int.tryParse(_awayScoreCtrl.text) ?? 0;
          _homeScoreCtrl.text = (prevHome + (isHome ? 1 : 0)).toString();
          _awayScoreCtrl.text = (prevAway + (isHome ? 0 : 1)).toString();
        });
      }

      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Goal added')));
      });
    } on FirebaseException catch (fe) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = fe.code == 'permission-denied' ? 'Permission denied: cannot add goal' : 'Failed to add goal: ${fe.message}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      });
    } catch (e) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add goal: $e')));
      });
    }
  }

  Future<void> _saveStatsAction() async {
    if (!_isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only the tournament host can save stats')));
      });
      return;
    }

    setState(() => _saving = true);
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

      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Stats saved')));
      });
    } on FirebaseException catch (fe) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = fe.code == 'permission-denied' ? 'Permission denied: cannot save stats' : 'Save failed: ${fe.message}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      });
    } catch (e) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _matchStream,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Scaffold(appBar: AppBar(title: const Text('Match')), body: const Center(child: CircularProgressIndicator()));
        }

        if (snap.hasError) {
          return Scaffold(appBar: AppBar(title: const Text('Match')), body: Center(child: Text('Error: ${snap.error}', style: const TextStyle(color: Colors.red))));
        }

        final doc = snap.data;
        final data = doc?.data() ?? widget.matchData;

        _status = (data['matchStatus'] as String?) ?? 'notStarted';
        final phaseTs = data['phaseStart'] as Timestamp?;
        _phaseStart = phaseTs?.toDate();
        _firstHalfMin = (data['firstHalfDuration'] is num) ? (data['firstHalfDuration'] as num).toInt() : _firstHalfMin;
        _secondHalfMin = (data['secondHalfDuration'] is num) ? (data['secondHalfDuration'] as num).toInt() : _secondHalfMin;
        _persistedElapsed = (data['elapsedSeconds'] is num) ? (data['elapsedSeconds'] as num).toInt() : _persistedElapsed;

        final displayElapsed = _currentElapsedSeconds();
        final displayLabel = _status == 'notStarted'
            ? 'Not started'
            : _status == 'halfTime'
                ? 'Half Time'
                : _status == 'fullTime'
                    ? 'Full Time'
                    : _status == 'firstHalf'
                        ? '1st Half'
                        : _status == 'secondHalf'
                            ? '2nd Half'
                            : _status;

        final homeName = (data['homeName'] as String?) ?? '';
        final awayName = (data['awayName'] as String?) ?? '';
        final homeId = (data['homeId'] as String?) ?? (data['homeTeamId'] as String?) ?? '';
        final awayId = (data['awayId'] as String?) ?? (data['awayTeamId'] as String?) ?? '';

        return Scaffold(
          appBar: AppBar(
            title: const Text('Match Details'),
            actions: [
              if (_isHost)
                IconButton(
                  icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.save),
                  onPressed: _saving ? null : _saveStatsAction,
                  tooltip: 'Save scores & stats',
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(homeName, textAlign: TextAlign.left, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 6),
                                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                                  stream: _matchRef.collection('goals').orderBy('timestamp', descending: false).snapshots(),
                                  builder: (c, goalsSnap) {
                                    if (!goalsSnap.hasData) return const SizedBox();
                                    final goals = goalsSnap.data!.docs.map((d) => d.data()).where((g) => g['teamIsHome'] == true).toList();
                                    if (goals.isEmpty) return const SizedBox();
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: goals.map<Widget>((g) {
                                        final disp = (g['display'] as String?) ?? ((g['minute'] != null ? "${g['minute']}' " : '') + (g['scorer'] ?? ''));
                                        return Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(disp, style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
                                        );
                                      }).toList(),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    if (_isHost)
                                      IconButton(
                                        icon: const Icon(Icons.add_circle_outline, color: Colors.green),
                                        tooltip: 'Add goal to home',
                                        onPressed: () => _showPlayersPickerAndAddGoal(isHome: true, teamId: homeId),
                                      )
                                    else
                                      const SizedBox(width: 48),
                                    Expanded(
                                      child: TextField(
                                        controller: _homeScoreCtrl,
                                        textAlign: TextAlign.center,
                                        keyboardType: TextInputType.number,
                                        readOnly: !_isHost,
                                        decoration: const InputDecoration(border: UnderlineInputBorder()),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Text('vs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _awayScoreCtrl,
                                        textAlign: TextAlign.center,
                                        keyboardType: TextInputType.number,
                                        readOnly: !_isHost,
                                        decoration: const InputDecoration(border: UnderlineInputBorder()),
                                      ),
                                    ),
                                    if (_isHost)
                                      IconButton(
                                        icon: const Icon(Icons.add_circle_outline, color: Colors.green),
                                        tooltip: 'Add goal to away',
                                        onPressed: () => _showPlayersPickerAndAddGoal(isHome: false, teamId: awayId),
                                      )
                                    else
                                      const SizedBox(width: 48),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Text(displayLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  const SizedBox(width: 12),
                                  Text(_formatMMSS(displayElapsed), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                ]),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(awayName, textAlign: TextAlign.right, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 6),
                                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                                  stream: _matchRef.collection('goals').orderBy('timestamp', descending: false).snapshots(),
                                  builder: (c, goalsSnap) {
                                    if (!goalsSnap.hasData) return const SizedBox();
                                    final goals = goalsSnap.data!.docs.map((d) => d.data()).where((g) => g['teamIsHome'] == false).toList();
                                    if (goals.isEmpty) return const SizedBox();
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: goals.map<Widget>((g) {
                                        final disp = (g['display'] as String?) ?? ((g['minute'] != null ? "${g['minute']}' " : '') + (g['scorer'] ?? ''));
                                        return Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(disp, style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
                                        );
                                      }).toList(),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Stats', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (widget.tournamentMetrics.isEmpty)
                const Text('No stats enabled for this tournament.')
              else
                Column(
                  children: widget.tournamentMetrics.keys.where((k) => widget.tournamentMetrics[k] == true).map((key) {
                    final homeVal = int.tryParse(_homeCtrls[key]?.text ?? '') ?? 0;
                    final awayVal = int.tryParse(_awayCtrls[key]?.text ?? '') ?? 0;
                    final label = '${key[0].toUpperCase()}${key.substring(1)}';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: Row(
                              children: [
                                if (_isHost)
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () {
                                      final cur = int.tryParse(_homeCtrls[key]?.text ?? '') ?? 0;
                                      _homeCtrls[key]?.text = (cur + 1).toString();
                                      setState(() {});
                                    },
                                  )
                                else
                                  const SizedBox(width: 48),
                                Expanded(child: Text(homeVal.toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                              ],
                            ),
                          ),
                          Expanded(child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
                          SizedBox(
                            width: 120,
                            child: Row(
                              children: [
                                Expanded(child: Text(awayVal.toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                                if (_isHost)
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () {
                                      final cur = int.tryParse(_awayCtrls[key]?.text ?? '') ?? 0;
                                      _awayCtrls[key]?.text = (cur + 1).toString();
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
              const SizedBox(height: 12),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _matchRef.collection('goals').orderBy('timestamp', descending: false).snapshots(),
                builder: (ctx, goalsSnap) {
                  if (goalsSnap.connectionState == ConnectionState.waiting) return const SizedBox();
                  final goals = goalsSnap.data?.docs.map((d) => d.data()).toList() ?? <Map<String, dynamic>>[];
                  if (goals.isEmpty) return const SizedBox();
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Goals', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          for (var g in goals)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                '${g['display'] ?? ((g['minute'] != null ? "${g['minute']}' " : '') + (g['scorer'] ?? 'Unknown'))}${g['assist'] != null ? ' (assist: ${g['assist']})' : ''} ${g['teamIsHome'] == true ? '(Home)' : '(Away)'}',
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.all(8),
            child: _isHost
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ElevatedButton(
                        onPressed: (_status == 'notStarted' || _status == 'halfTime') ? _startMatchAction : null,
                        child: const Text('Start Match'),
                      ),
                      ElevatedButton(
                        onPressed: (_status == 'halfTime' || _status == 'firstHalf') ? _startSecondHalfAction : null,
                        child: const Text('Start 2nd Half'),
                      ),
                      ElevatedButton(
                        onPressed: (_status == 'fullTime') ? null : _finishMatchAction,
                        child: const Text('Finish Match'),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}