import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class KnockoutRoundView extends StatelessWidget {
  final String docId;
  final bool isHost;
  final Function(String matchId) onEditSchedule;
  final Function(String matchId, Map<String, dynamic> matchData) onScoreEntry;

  const KnockoutRoundView({
    super.key,
    required this.docId,
    required this.isHost,
    required this.onEditSchedule,
    required this.onScoreEntry,
  });

  @override
  Widget build(BuildContext context) {
    final knockoutRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(docId)
        .collection('knockoutMatches');

    return StreamBuilder<QuerySnapshot>(
      stream: knockoutRef.snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return SizedBox();

        final matches = snapshot.data!.docs;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '🏆 Knockout Stage',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.indigo),
              ),
              const SizedBox(height: 8),
              ...matches.map((doc) {
                final data = doc.data() as Map<String, dynamic>;
                data['id'] = doc.id;
                return _knockoutMatchCard(context, data);
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _knockoutMatchCard(BuildContext context, Map<String, dynamic> match) {
    final teamA = match['teamA'] ?? 'Team A';
    final teamB = match['teamB'] ?? 'Team B';
    final scoreA = match['teamAScore']?.toString() ?? '';
    final scoreB = match['teamBScore']?.toString() ?? '';
    final played = match['played'] == true;
    final mom = match['mom'];
    final roundRaw = (match['round'] ?? '').toString().toLowerCase();

    final roundLabel = roundRaw == 'semi1'
        ? 'SEMI-FINAL 1'
        : roundRaw == 'semi2'
            ? 'SEMI-FINAL 2'
            : 'FINAL';

    final cardColor = roundRaw == 'final'
        ? Colors.yellow.shade100
        : played ? Colors.green.shade50 : Colors.orange.shade100;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          roundLabel,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.deepPurple),
        ),
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 3,
          margin: const EdgeInsets.only(top: 6, bottom: 8),
          color: cardColor,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _teamColumn(teamA, scoreA, played)),
                    Column(children: [SizedBox(height: 6), Text('vs')]),
                    Expanded(child: _teamColumn(teamB, scoreB, played)),
                  ],
                ),
                if (played && mom != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '👑 Player of the Match: $mom',
                      style: TextStyle(fontWeight: FontWeight.w600, color: Colors.indigo),
                    ),
                  ),
                if (isHost && !played)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: Icon(Icons.calendar_month, color: Colors.deepPurple),
                        tooltip: 'Edit Schedule',
                        onPressed: () => onEditSchedule(match['id']),
                      ),
                      IconButton(
                        icon: Icon(Icons.edit, color: Colors.indigo),
                        tooltip: 'Enter Score',
                        onPressed: () => onScoreEntry(match['id'], match),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _teamColumn(String team, String score, bool played) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(team, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(
          played ? score : '🕒 Upcoming...',
          style: TextStyle(fontSize: 18, color: played ? Colors.green : Colors.orange),
        ),
      ],
    );
  }
}