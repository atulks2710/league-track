import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class BeautifulPointsTableScreen extends StatefulWidget {
  final String tournamentId;

  const BeautifulPointsTableScreen({
    Key? key,
    required this.tournamentId,
  }) : super(key: key);

  @override
  _BeautifulPointsTableScreenState createState() =>
      _BeautifulPointsTableScreenState();
}

class _BeautifulPointsTableScreenState
    extends State<BeautifulPointsTableScreen> {
  bool _seedingDone = false;

  @override
  void initState() {
    super.initState();
    _seedPointsTable();
  }

  /// Keep seeding in the background so points docs exist for updates,
  /// but the UI will hide rows where no matches have been played yet.
  Future<void> _seedPointsTable() async {
    final tournRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId);
    final joinedSnap = await tournRef.collection('joinedTeams').get();
    final tableRef = tournRef.collection('pointsTable');

    final batch = FirebaseFirestore.instance.batch();
    for (var teamDoc in joinedSnap.docs) {
      final teamId = teamDoc.id;
      final ptsDoc = await tableRef.doc(teamId).get();
      if (!ptsDoc.exists) {
        batch.set(tableRef.doc(teamId), {
          'teamName': teamDoc['teamName'] as String,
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

    await batch.commit();
    if (mounted) setState(() => _seedingDone = true);
  }

  int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    if (!_seedingDone) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final pointsRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('pointsTable')
        .orderBy('points', descending: true);

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: StreamBuilder<QuerySnapshot>(
          stream: pointsRef.snapshots(),
          builder: (ctx, snap) {
            if (snap.hasError) {
              return Center(child: Text('Error: ${snap.error}'));
            }
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final allDocs = snap.data?.docs ?? [];

            // Filter out teams that have not played any matches (matchesPlayed == 0 or missing)
            final visibleDocs = allDocs.where((d) {
              final m = (d.data() as Map<String, dynamic>?)?['matchesPlayed'];
              final mp = _safeInt(m);
              return mp > 0;
            }).toList();

            if (visibleDocs.isEmpty) {
              return const Center(
                child: Text(
                  'Point table will be updated after the league starts.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              );
            }

            return Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    child: DataTable(
                      headingRowColor:
                          MaterialStateProperty.all(Colors.blueGrey.shade50),
                      columnSpacing: 16,
                      headingTextStyle: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                      columns: const [
                        DataColumn(label: Text('#')),
                        DataColumn(label: Text('Team')),
                        DataColumn(label: Text('MP')),
                        DataColumn(label: Text('W')),
                        DataColumn(label: Text('D')),
                        DataColumn(label: Text('L')),
                        DataColumn(label: Text('GF')),
                        DataColumn(label: Text('GA')),
                        DataColumn(label: Text('GD')),
                        DataColumn(label: Text('Pts')),
                      ],
                      rows: List.generate(visibleDocs.length, (i) {
                        final d = visibleDocs[i].data()! as Map<String, dynamic>;
                        final mp = _safeInt(d['matchesPlayed']);
                        final w = _safeInt(d['wins']);
                        final dr = _safeInt(d['draws']);
                        final l = _safeInt(d['losses']);
                        final gf = _safeInt(d['goalsFor']);
                        final ga = _safeInt(d['goalsAgainst']);
                        final pts = _safeInt(d['points']);
                        final gd = gf - ga;

                        return DataRow(
                          color: MaterialStateProperty.all(
                            i.isEven ? Colors.grey[50] : Colors.white,
                          ),
                          cells: [
                            DataCell(Text('${i + 1}')),
                            DataCell(Text(d['teamName'] as String? ?? 'Team')),
                            DataCell(Text('$mp')),
                            DataCell(Text('$w')),
                            DataCell(Text('$dr')),
                            DataCell(Text('$l')),
                            DataCell(Text('$gf')),
                            DataCell(Text('$ga')),
                            DataCell(Text('$gd')),
                            DataCell(Text('$pts')),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}