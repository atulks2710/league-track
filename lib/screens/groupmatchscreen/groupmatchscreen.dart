import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:appdemo/screens/groupmatchdetailscreen/groupmatchdetailscreen.dart';

class GroupMatchScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> tournamentData;

  const GroupMatchScreen({
    Key? key,
    required this.docId,
    required this.tournamentData,
  }) : super(key: key);

  @override
  _GroupMatchScreenState createState() => _GroupMatchScreenState();
}

class _GroupMatchScreenState extends State<GroupMatchScreen> {
  bool _isHost = false;
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    _isHost = uid == widget.tournamentData['creatorId'];
  }

  void _showFixtureDialog() {
    bool homeAndAway = false;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Fixtures'),
        content: StatefulBuilder(
          builder: (_, setState2) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<bool>(
                title: const Text('Single Round Robin'),
                value: false,
                groupValue: homeAndAway,
                onChanged: (v) => setState2(() => homeAndAway = v!),
              ),
              RadioListTile<bool>(
                title: const Text('Double Round Robin'),
                value: true,
                groupValue: homeAndAway,
                onChanged: (v) => setState2(() => homeAndAway = v!),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _createFixtures(homeAndAway: homeAndAway);
            },
            child: const Text('Generate'),
          ),
        ],
      ),
    );
  }

  /// Round-robin generator (keeps first team fixed, rotates the rest).
  List<Map<String, dynamic>> _buildRoundRobin(
      List<Map<String, String>> teams, bool homeAndAway) {
    if (teams.length < 2) return [];

    // Pad with a bye if odd
    if (teams.length.isOdd) {
      teams = List.from(teams)..add({'id': 'bye', 'name': '— Bye —'});
    }

    final n = teams.length;
    final half = n ~/ 2;
    final fixtures = <Map<String, dynamic>>[];

    for (var round = 0; round < n - 1; round++) {
      for (var i = 0; i < half; i++) {
        final t1 = teams[i];
        final t2 = teams[n - 1 - i];

        if (t1['id'] != 'bye' && t2['id'] != 'bye') {
          fixtures.add({
            'homeId': t1['id'],
            'homeName': t1['name'],
            'awayId': t2['id'],
            'awayName': t2['name'],
            'matchday': round + 1,
          });
          if (homeAndAway) {
            fixtures.add({
              'homeId': t2['id'],
              'homeName': t2['name'],
              'awayId': t1['id'],
              'awayName': t1['name'],
              'matchday': (n - 1) + round + 1,
            });
          }
        }
      }

      // rotate (first team stays fixed)
      teams = [
        teams[0],
        teams.last,
        ...teams.sublist(1, n - 1),
      ];
    }

    return fixtures;
  }

  Future<void> _createFixtures({required bool homeAndAway}) async {
    setState(() => _isGenerating = true);
    debugPrint('🔧 _createFixtures started; homeAndAway=$homeAndAway');

    try {
      // 1) Verify current user is creator
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final creatorId = widget.tournamentData['creatorId'] as String?;
      debugPrint('🔑 currentUid=$uid creatorId=$creatorId');
      if (uid == null) {
        final msg = 'You are not signed in.';
        debugPrint('⚠️ $msg');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        return;
      }
      if (creatorId == null || uid != creatorId) {
        final msg = 'Only the tournament creator can generate fixtures.';
        debugPrint('⚠️ $msg');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      // 2) Load teams
      final teamsSnap = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('joinedTeams')
          .get();
      debugPrint('📥 joinedTeams count=${teamsSnap.docs.length}');
      final teams = teamsSnap.docs
          .map((d) {
            final data = d.data() as Map<String, dynamic>;
            return {
              'id': d.id,
              'name': (data['teamName'] ?? data['name'] ?? 'NO_NAME').toString()
            };
          })
          .toList()
          .cast<Map<String, String>>();
      debugPrint('📋 teams: ${teams.map((t) => t['name']).join(', ')}');

      if (teams.length < 2) {
        final msg = 'Need at least 2 teams to schedule; found ${teams.length}';
        debugPrint('⚠️ $msg');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      // 3) Build fixtures
      final fixtures = _buildRoundRobin(teams, homeAndAway);
      debugPrint('⚽ fixtures generated count=${fixtures.length}');
      for (var f in fixtures) {
        debugPrint('   md${f['matchday']}: ${f['homeName']} vs ${f['awayName']}');
      }
      if (fixtures.isEmpty) {
        final msg = 'No fixtures generated (internal error).';
        debugPrint('⚠️ $msg');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      // 4) Prepare batch write
      final col = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('groupMatches');
      final batch = FirebaseFirestore.instance.batch();

      // delete existing fixtures
      final existing = await col.get();
      debugPrint('🗑 existing fixtures count=${existing.docs.length}');
      for (var d in existing.docs) batch.delete(d.reference);

      for (var fx in fixtures) {
        final ref = col.doc();
        batch.set(ref, {...fx, 'createdAt': FieldValue.serverTimestamp()});
      }

      // 5) Commit
      try {
        await batch.commit();
        debugPrint('✅ batch.commit succeeded');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Fixtures scheduled successfully')),
        );
      } on FirebaseException catch (fe) {
        debugPrint('❌ FirebaseException during commit: ${fe.code} ${fe.message}');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Firestore write failed: ${fe.message}')),
        );
        return;
      } catch (e) {
        debugPrint('❌ Unknown error during commit: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Write failed: $e')),
        );
        return;
      }
    } catch (e, st) {
      debugPrint('❌ Error in _createFixtures overall: $e\n$st');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error scheduling fixtures: $e')),
      );
    } finally {
      setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchesStream = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('groupMatches')
        .orderBy('matchday')
        .snapshots();

    return Scaffold(
      appBar: AppBar(title: const Text('Group Matches')),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot>(
          stream: matchesStream,
          builder: (ctx, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    'Error:\n${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data?.docs ?? [];
            if (docs.isEmpty) {
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    if (_isHost)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: ElevatedButton.icon(
                          onPressed: _isGenerating ? null : _showFixtureDialog,
                          icon: _isGenerating
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.add),
                          label: Text(_isGenerating ? 'Scheduling…' : 'Generate Matches'),
                        ),
                      ),
                    const SizedBox(height: 32),
                    const Center(child: Text('No matches created yet')),
                    const SizedBox(height: 400),
                  ],
                ),
              );
            }

            // Group by matchday
            final byDay = <int, List<QueryDocumentSnapshot>>{};
            for (var d in docs) {
              final md = d['matchday'] as int? ?? 0;
              byDay.putIfAbsent(md, () => []).add(d);
            }
            final days = byDay.keys.toList()..sort();

            final children = <Widget>[];

            if (_isHost) {
              children.add(
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: ElevatedButton.icon(
                    onPressed: _isGenerating ? null : _showFixtureDialog,
                    icon: _isGenerating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: Text(_isGenerating ? 'Scheduling…' : 'Generate Matches'),
                  ),
                ),
              );
            }

            for (var day in days) {
              children.add(
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Matchday $day',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              );

              for (var doc in byDay[day]!) {
                final data = doc.data()! as Map<String, dynamic>;
                final home = (data['homeName'] as String?) ?? '';
                final away = (data['awayName'] as String?) ?? '';

                children.add(
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => GroupMatchDetailScreen(
                              docId: widget.docId,
                              matchId: doc.id,
                              matchData: data,
                              tournamentMetrics: widget.tournamentData['tournamentMetrics'] as Map<String, dynamic>,
                              creatorId: widget.tournamentData['creatorId'] as String,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(home, textAlign: TextAlign.left, style: const TextStyle(fontSize: 16)),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8.0),
                              child: Text('vs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            ),
                            Expanded(
                              child: Text(away, textAlign: TextAlign.right, style: const TextStyle(fontSize: 16)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            );
          },
        ),
      ),
    );
  }
}