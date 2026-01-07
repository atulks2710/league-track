import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class GroupTableScreen extends StatelessWidget {
  final String docId;
  const GroupTableScreen({Key? key, required this.docId}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final tournamentRef = FirebaseFirestore.instance.collection('tournaments').doc(docId);
    final pointsRef = tournamentRef.collection('pointsTable');
    final joinedRef = tournamentRef.collection('joinedTeams');

    return Scaffold(
   
      body: StreamBuilder<QuerySnapshot>(
        stream: pointsRef.snapshots(),
        builder: (context, pointsSnapshot) {
          return StreamBuilder<QuerySnapshot>(
            stream: joinedRef.snapshots(),
            builder: (context, joinedSnapshot) {
              if (!joinedSnapshot.hasData || !pointsSnapshot.hasData) {
                return Center(child: CircularProgressIndicator());
              }

              final joinedTeams = joinedSnapshot.data!.docs
                  .map((doc) => doc['teamName'] as String)
                  .toSet();

              final pointsMap = {
                for (var doc in pointsSnapshot.data!.docs)
                  (doc['teamName'] as String): doc.data() as Map<String, dynamic>
              };

              final allTeams = joinedTeams.map((name) {
                final stats = pointsMap[name] ?? {};
                final gs = stats['goalsScored'] ?? 0;
                final gc = stats['goalsConceded'] ?? 0;
                final gd = gs - gc;

                return {
                  'teamName': name,
                  'played': stats['played'] ?? 0,
                  'won': stats['won'] ?? 0,
                  'draw': stats['draw'] ?? 0,
                  'lost': stats['lost'] ?? 0,
                  'goalsScored': gs,
                  'goalsConceded': gc,
                  'gd': gd,
                  'points': stats['points'] ?? 0,
                };
              }).toList();

              allTeams.sort((a, b) {
                final pA = a['points'] as int;
                final pB = b['points'] as int;
                if (pB != pA) return pB.compareTo(pA);

                final gdA = a['gd'] as int;
                final gdB = b['gd'] as int;
                return gdB.compareTo(gdA);
              });

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  DataTable(
                    headingRowColor: MaterialStateProperty.all(Colors.indigo.shade100),
                    dataRowColor: MaterialStateProperty.all(Colors.grey.shade50),
                    columnSpacing: 12,
                    columns: const [
                      DataColumn(label: Text('Team')),
                      DataColumn(label: Text('P')),
                      DataColumn(label: Text('W')),
                      DataColumn(label: Text('D')),
                      DataColumn(label: Text('L')),
                      DataColumn(label: Text('GF')),
                      DataColumn(label: Text('GA')),
                      DataColumn(label: Text('GD')),
                      DataColumn(label: Text('Pts')),
                    ],
                    rows: allTeams.map((team) {
                      return DataRow(cells: [
                        DataCell(Text(team['teamName'])),
                        DataCell(Text('${team['played']}')),
                        DataCell(Text('${team['won']}')),
                        DataCell(Text('${team['draw']}')),
                        DataCell(Text('${team['lost']}')),
                        DataCell(Text('${team['goalsScored']}')),
                        DataCell(Text('${team['goalsConceded']}')),
                        DataCell(Text('${team['gd']}')),
                        DataCell(Text('${team['points']}')),
                      ]);
                    }).toList(),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}