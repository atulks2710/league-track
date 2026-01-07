import 'dart:async';
import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:appdemo/screens/knockoutplayers/knockoutplayersscreen.dart';
import 'package:appdemo/screens/matchdetailscreen/matchdetailscreen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class KnockoutStatsScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> tournamentData;

  const KnockoutStatsScreen({
    Key? key,
    required this.docId,
    required this.tournamentData,
  }) : super(key: key);

  @override
  _KnockoutStatsScreenState createState() => _KnockoutStatsScreenState();
}

class _KnockoutStatsScreenState extends State<KnockoutStatsScreen> {
  bool isHost = false;
  bool hasScheduled = false;
  String? currentStage;
  int selectedTab = 0;

  String? _champion;
  late ConfettiController _confettiController;
  StreamSubscription<QuerySnapshot>? _matchesSub;

  final List<int> bracketSizes = [64, 32, 16, 8, 4, 2];
  final Map<int, String> stageNames = {
    64: 'Round of 64',
    32: 'Round of 32',
    16: 'Round of 16',
     8: 'Quarterfinals',
     4: 'Semifinals',
     2: 'Final',
  };

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser!.uid;
    isHost = uid == widget.tournamentData['creatorId'] as String;

    _confettiController =
        ConfettiController(duration: const Duration(seconds: 3));

    _matchesSub = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('knockoutMatches')
        .snapshots()
        .listen(_onMatchesUpdate);

    _loadLatestStage();
  }

  @override
  void dispose() {
    _matchesSub?.cancel();
    _confettiController.dispose();
    super.dispose();
  }

  Future<void> _loadLatestStage() async {
    final coll = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('knockoutMatches');
    final snap = await coll
        .orderBy('createdAt', descending: true)
        .limit(1)
        .get();

    if (snap.docs.isNotEmpty) {
      setState(() {
        hasScheduled = true;
        currentStage = snap.docs.first['stage'] as String?;
      });
    }
  }

  bool _isPowerOfTwo(int n) => n > 1 && (n & (n - 1)) == 0;

  Future<void> _onSchedulePressed() async {
    try {
      final coll = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('knockoutMatches');
      if (!hasScheduled) {
        await _scheduleFirstRound(coll);
      } else {
        await _advanceToNextStage(coll);
      }
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _scheduleFirstRound(
      CollectionReference<Map<String, dynamic>> coll) async {
    final joinedSnap = await FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('joinedTeams')
        .get();
    final teams =
        joinedSnap.docs.map((d) => d['teamName'] as String).toList();
    final n = teams.length;
    if (!_isPowerOfTwo(n)) throw 'Need 2ⁿ teams to start; got $n';

    final stage = stageNames[n]!;
    final exist =
        await coll.where('stage', isEqualTo: stage).limit(1).get();
    if (exist.docs.isNotEmpty) throw '$stage already scheduled';

    final confirm = await _confirmDialog(
      title: 'Schedule $stage?',
      content: 'Pair $n teams randomly.',
    );
    if (confirm != true) return;

    teams.shuffle(Random());
    for (var i = 0; i < n; i += 2) {
      await coll.add({
        'teamA': teams[i],
        'teamB': teams[i + 1],
        'scoreA': 0,
        'scoreB': 0,
        'penaltyA': null,
        'penaltyB': null,
        'halfState': 'notStarted',
        'timerStart': null,
        'firstHalfMin': 45,
        'secondHalfMin': 45,
        'stage': stage,
        'metrics': {},
        'ended': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    setState(() {
      hasScheduled = true;
      currentStage = stage;
    });
    _showSnack('$stage scheduled');
  }

  Future<void> _advanceToNextStage(
      CollectionReference<Map<String, dynamic>> coll) async {
    if (currentStage == null) throw 'No current stage to advance';

    final snap =
        await coll.where('stage', isEqualTo: currentStage).get();
    final winners = <String>[];
    for (var d in snap.docs) {
      final data = d.data();
      final sA = data['scoreA'] as int? ?? 0;
      final sB = data['scoreB'] as int? ?? 0;
      final pA = data['penaltyA'] as int? ?? 0;
      final pB = data['penaltyB'] as int? ?? 0;

      late String winner;
      if (sA > sB) winner = data['teamA'] as String;
      else if (sB > sA) winner = data['teamB'] as String;
      else if (pA > pB) winner = data['teamA'] as String;
      else if (pB > pA) winner = data['teamB'] as String;
      else throw 'Match ${d.id} has no winner';

      winners.add(winner);
    }

    final n = winners.length;
    if (!_isPowerOfTwo(n) || n < 2) {
      throw 'Insufficient winners to advance: $n';
    }

    final nextStage = stageNames[n]!;
    final exist =
        await coll.where('stage', isEqualTo: nextStage).limit(1).get();
    if (exist.docs.isNotEmpty) throw '$nextStage already scheduled';

    final confirm = await _confirmDialog(
      title: 'Advance to $nextStage?',
      content: 'Create $nextStage from $n winners.',
    );
    if (confirm != true) return;

    for (var i = 0; i < n; i += 2) {
      await coll.add({
        'teamA': winners[i],
        'teamB': winners[i + 1],
        'scoreA': 0,
        'scoreB': 0,
        'penaltyA': null,
        'penaltyB': null,
        'halfState': 'notStarted',
        'timerStart': null,
        'firstHalfMin': 45,
        'secondHalfMin': 45,
        'stage': nextStage,
        'metrics': {},
        'ended': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    setState(() => currentStage = nextStage);
    _showSnack('$nextStage scheduled');
  }  Future<bool?> _confirmDialog({
    required String title,
    required String content,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Go')),
        ],
      ),
    );
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  void _onMatchesUpdate(QuerySnapshot snap) {
    final finalStage = stageNames[2]; // 'Final'
    if (finalStage == null) return;

    final finals = snap.docs.where((d) => d['stage'] == finalStage);
    if (finals.length == 1) {
      final data = finals.first.data() as Map<String, dynamic>;
      final ended = data['ended'] as bool? ?? false;
      if (ended && _champion == null) {
        final sA = data['scoreA'] as int? ?? 0;
        final sB = data['scoreB'] as int? ?? 0;
        final pA = data['penaltyA'] as int? ?? 0;
        final pB = data['penaltyB'] as int? ?? 0;

        late String winner;
        if (sA > sB) winner = data['teamA'] as String;
        else if (sB > sA) winner = data['teamB'] as String;
        else if (pA > pB) winner = data['teamA'] as String;
        else winner = data['teamB'] as String;

        setState(() => _champion = winner);
        _confettiController.play();
      }
    }
  }

  String _formatElapsed(Duration d) {
    final mm = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final ss = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String _computeStatus({
    required String halfState,
    required Duration elapsed,
    required bool ended,
    int? penA,
    int? penB,
  }) {
    // log raw state for debugging
    print('⏱ halfState="$halfState", ended=$ended, penA=$penA, penB=$penB');

    final state = halfState.toLowerCase();

    if (ended) return 'Full Time';
    if (penA != null && penB != null) return 'Full Time';

    if (state.contains('running')) {
      final prefix = state.contains('extra') ? 'Live (ET)' : 'Live';
      return '$prefix - ${_formatElapsed(elapsed)}';
    }

    if (state.contains('break') || state.contains('half')) {
      // detect first-half vs second-half
      if (state.contains('first') && !state.contains('extra')) {
        return 'Half Time';
      }
      if (state.contains('extra') && state.contains('first')) {
        return 'Extra Half Time';
      }
      // all other breaks → full time
      return 'Full Time';
    }

    return 'VS';
  }

  Widget buildMatchesTab() {
    final stream = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('knockoutMatches')
        .orderBy('createdAt')
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (ctx, snap) {
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());

        final docs = snap.data!.docs;
        if (docs.isEmpty) {
          return Center(
            child: isHost
                ? ElevatedButton(
                    onPressed: _onSchedulePressed,
                    child: const Text('Schedule First Round'),
                  )
                : const Text('No matches scheduled yet.'),
          );
        }

        final grouped = <String, List<QueryDocumentSnapshot>>{};
        for (var d in docs) {
          final s = d['stage'] as String;
          grouped.putIfAbsent(s, () => []).add(d);
        }

        final stagesToShow = bracketSizes
            .map((n) => stageNames[n])
            .where((s) => s != null && grouped.containsKey(s))
            .cast<String>()
            .toList();

        return StreamBuilder<int>(
          stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
          builder: (_, __) {
            return ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 12),
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemCount: stagesToShow.length,
              itemBuilder: (ctx, idx) {
                final stage = stagesToShow[idx];
                final matches = grouped[stage]!;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      color: Colors.deepPurple,
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        stage,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    for (var doc in matches) _buildMatchRow(doc),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
    Widget _buildMatchRow(QueryDocumentSnapshot docSnap) {
    final d = docSnap.data()! as Map<String, dynamic>;
    final teamA = d['teamA'] as String? ?? '';
    final teamB = d['teamB'] as String? ?? '';
    final scoreA = d['scoreA'] as int? ?? 0;
    final scoreB = d['scoreB'] as int? ?? 0;
    final penA = d['penaltyA'] as int?;
    final penB = d['penaltyB'] as int?;
    final motm = d['manOfTheMatch'] as String?;

    final halfState = d['halfState'] as String? ?? 'notStarted';
    final firstHalfMin = d['firstHalfMin'] as int? ?? 0;
    final started = d['timerStart'] as Timestamp?;
    final elapsed = () {
      if (started != null && halfState.endsWith('running')) {
        final base = halfState.startsWith('second') ? firstHalfMin * 60 : 0;
        return Duration(
          seconds:
              base + DateTime.now().difference(started.toDate()).inSeconds,
        );
      }
      return Duration.zero;
    }();

    final ended = (d['ended'] as bool?) ?? false;
    final status = _computeStatus(
      halfState: halfState,
      elapsed: elapsed,
      ended: ended,
      penA: penA,
      penB: penB,
    );

    final rawMetrics =
        widget.tournamentData['tournamentMetrics'] as Map<String, dynamic>? ??
            {};
    final matchMetrics = <String, bool>{};
    rawMetrics.forEach((k, v) {
      if (v is bool) matchMetrics[k] = v;
    });

    return Column(
      children: [
        InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MatchDetailScreen(
                  tournamentId: widget.docId,
                  matchId: docSnap.id,
                  isHost: isHost,
                  matchMetrics: matchMetrics,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(teamA,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('$scoreA',
                          style: const TextStyle(fontSize: 18)),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                Text(status,
                    style: const TextStyle(
	                fontWeight: FontWeight.bold,
	                fontSize: 16,
	            )
	        ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(teamB,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('$scoreB',
                          style: const TextStyle(fontSize: 18)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        if (penA != null && penB != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Penalties: $penA – $penB',
                style: const TextStyle(fontSize: 15)),
          ),

        if (motm != null && motm.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.star, color: Colors.amber, size: 16),
                const SizedBox(width: 4),
                Text('Man of the Match: $motm',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),

        const Divider(indent: 16, endIndent: 16, height: 1),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.tournamentData['name'] as String? ?? 'Knockout';

    return Scaffold(
      appBar: AppBar(title: Text('$title Knockout')),
      body: Stack(
        children: [
          Column(
            children: [
              if (_champion != null)
                Card(
                  margin: const EdgeInsets.all(12),
                  color: Colors.amber.shade200,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        '🏆 Champion: $_champion',
                        style:
                            const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),

              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _tabButton('Matches', 0),
                    const SizedBox(width: 16),
                    _tabButton('Players', 1),
                  ],
                ),
              ),

              Expanded(
                child: selectedTab == 0
                    ? buildMatchesTab()
                    : KnockoutPlayersScreen(docId: widget.docId),
              ),
            ],
          ),

          if (_champion != null)
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confettiController,
                blastDirectionality: BlastDirectionality.explosive,
                shouldLoop: false,
                colors: const [
                  Colors.green,
                  Colors.blue,
                  Colors.pink,
                  Colors.orange,
                  Colors.purple
                ],
                emissionFrequency: 0.05,
                numberOfParticles: 30,
                maxBlastForce: 20,
                minBlastForce: 5,
                gravity: 0.3,
              ),
            ),
        ],
      ),
      floatingActionButton: isHost
          ? FloatingActionButton.extended(
              onPressed: _onSchedulePressed,
              icon: const Icon(Icons.schedule),
              label: Text(!hasScheduled ? 'Schedule' : 'Advance'),
            )
          : null,
    );
  }

  Widget _tabButton(String label, int idx) {
    final sel = selectedTab == idx;
    return TextButton(
      onPressed: () => setState(() => selectedTab = idx),
      style: TextButton.styleFrom(
        backgroundColor: sel ? Colors.deepPurple : null,
        foregroundColor: sel ? Colors.white : Colors.black54,
      ),
      child: Text(label),
    );
  }
}