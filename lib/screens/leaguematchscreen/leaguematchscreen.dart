import 'dart:async';
import 'package:appdemo/widgets/match_timer_label.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:appdemo/screens/leaguematchdetailscreen/leaguematchdeatilscreen.dart' hide MatchTimerLabel;

class LeagueMatchScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> tournamentData;

  const LeagueMatchScreen({
    Key? key,
    required this.docId,
    required this.tournamentData,
  }) : super(key: key);

  @override
  _LeagueMatchScreenState createState() => _LeagueMatchScreenState();
}

class _LeagueMatchScreenState extends State<LeagueMatchScreen> {
  bool isHost = false;
  final CollectionReference tournamentsColl =
      FirebaseFirestore.instance.collection('tournaments');

  @override
  void initState() {
    super.initState();
    _determineHost();
  }

  void _determineHost() {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final creatorId = widget.tournamentData['creatorId'] as String? ?? '';
    setState(() => isHost = uid == creatorId);
  }

  Future<void> _onSchedulePressed() async {
    final choice = await showDialog<_RoundRobinType>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Schedule Matches'),
        content: const Text('Choose scheduling format:'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _RoundRobinType.single),
            child: const Text('Single Round-Robin'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, _RoundRobinType.double),
            child: const Text('Double Round-Robin'),
          ),
        ],
      ),
    );
    if (choice != null) {
      await _generateAndSaveFixtures(choice);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Matches scheduled: ${choice == _RoundRobinType.single ? 'Single' : 'Double'}',
          ),
        ),
      );
    }
  }

  Future<void> _generateAndSaveFixtures(_RoundRobinType type) async {
  final joinedSnap = await tournamentsColl
      .doc(widget.docId)
      .collection('joinedTeams')
      .get();

  // Build a list of (id, name) pairs
  final teams = joinedSnap.docs.map((d) => {
        'id': d.id,
        'name': d['teamName'] as String,
      }).toList();

  if (teams.length < 2) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Need at least two teams.')),
    );
    return;
  }

  // Use names for round-robin pairing
  final rounds = _createRoundRobin(teams.map((t) => t['name']!).toList(), type);
  final batch = FirebaseFirestore.instance.batch();
  final fixturesRef = tournamentsColl.doc(widget.docId).collection('fixtures');

  for (var roundIndex = 0; roundIndex < rounds.length; roundIndex++) {
    final fixtures = rounds[roundIndex];
    final roundNumber = roundIndex + 1;

    for (var fix in fixtures) {
      // Find the team objects by name
      final homeTeam = teams.firstWhere((t) => t['name'] == fix.home);
      final awayTeam = teams.firstWhere((t) => t['name'] == fix.away);

      final doc = fixturesRef.doc();
      batch.set(doc, {
        'teamHome': homeTeam['name'],
        'teamHomeId': homeTeam['id'],   // ✅ store ID
        'teamAway': awayTeam['name'],
        'teamAwayId': awayTeam['id'],   // ✅ store ID
        'round': roundNumber,
        'scoreHome': 0,
        'scoreAway': 0,
        'matchStatus': 'notStarted',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }
  await batch.commit();
}

   List<List<_Fixture>> _createRoundRobin(
      List<String> teams, _RoundRobinType type) {
    final list = List<String>.from(teams);
    if (list.length.isOdd) list.add('BYE');
    final n = list.length;
    final rounds = <List<_Fixture>>[];

    for (var round = 0; round < n - 1; round++) {
      final fixtures = <_Fixture>[];
      for (var i = 0; i < n / 2; i++) {
        final a = list[i];
        final b = list[n - 1 - i];
        if (a != 'BYE' && b != 'BYE') {
          fixtures.add(_Fixture(home: a, away: b));
        }
      }
      final last = list.removeLast();
      list.insert(1, last);
      rounds.add(fixtures);
    }

    if (type == _RoundRobinType.double) {
      final mirror = rounds
          .map((r) => r.map((f) => _Fixture(home: f.away, away: f.home)).toList())
          .toList();
      rounds.addAll(mirror);
    }

    return rounds;
  }

  @override
  Widget build(BuildContext context) {
    final fixturesStream = tournamentsColl
        .doc(widget.docId)
        .collection('fixtures')
        .orderBy('round')
        .snapshots();

    return Scaffold(
      body: StreamBuilder<QuerySnapshot>(
        stream: fixturesStream,
        builder: (ctx, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Error loading fixtures'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return _buildNoFixturesView();
          }
          return _buildFixtureList(docs);
        },
      ),
      floatingActionButton: isHost
          ? StreamBuilder<QuerySnapshot>(
              stream: tournamentsColl
                  .doc(widget.docId)
                  .collection('fixtures')
                  .limit(1)
                  .snapshots(),
              builder: (ctx, snap) {
                if (!snap.hasData || snap.data!.docs.isNotEmpty) {
                  return const SizedBox.shrink();
                }
                return FloatingActionButton.extended(
                  icon: const Icon(Icons.schedule),
                  label: const Text('Schedule Matches'),
                  onPressed: _onSchedulePressed,
                );
              },
            )
          : null,
    );
  }

  Widget _buildNoFixturesView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          isHost
              ? 'Tap below to schedule round-robin fixtures.'
              : 'Fixtures will be scheduled soon.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
      ),
    );
  }

  Widget _buildFixtureList(List<QueryDocumentSnapshot> docs) {
    // Group fixtures by round
    final grouped = <int, List<QueryDocumentSnapshot>>{};
    for (var d in docs) {
      final rnd = d['round'] as int;
      grouped.putIfAbsent(rnd, () => []).add(d);
    }
    final rounds = grouped.keys.toList()..sort();

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16, top: 16),
      itemCount: rounds.length,
      itemBuilder: (ctx, idx) {
        final round = rounds[idx];
        final fixtures = grouped[round]!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Matchday header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Matchday $round',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueGrey,
                ),
              ),
            ),

            // Fixture rows
            ...fixtures.map((doc) {
              final data = doc.data()! as Map<String, dynamic>;
              final home = data['teamHome'] as String;
              final away = data['teamAway'] as String;

              final homeScore = data['scoreHome'] as int? ?? 0;
              final awayScore = data['scoreAway'] as int? ?? 0;
              final status = data['matchStatus'] as String? ?? 'notStarted';

              // only show scores once the match is started
              final showScore = status != 'notStarted';
              final fixtureRef = doc.reference;

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 4,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LeagueMatchDetailScreen(
                          tournamentId: widget.docId,
                          fixtureId: doc.id,
                          tournamentData: widget.tournamentData,
                        ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    child: Row(
                      children: [
                        // Home Team + optional score under name
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                home,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (showScore) ...[
                                const SizedBox(height: 4),
                                Text(
                                  homeScore.toString(),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Live Timer / Status in center
                        Expanded(
                          child: Center(
                            child: MatchTimerLabel(fixtureRef: fixtureRef),
                          ),
                        ),

                        // Away Team + optional score under name
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                away,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (showScore) ...[
                                const SizedBox(height: 4),
                                Text(
                                  awayScore.toString(),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ],
        );
      },
    );
  }
}

// scheduling helper
enum _RoundRobinType { single, double }

// simple data-holder
class _Fixture {
  final String home;
  final String away;
  _Fixture({required this.home, required this.away});
}