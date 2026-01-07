// lib/screens/knockoutplayers/knockoutplayersscreen.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class KnockoutPlayersScreen extends StatefulWidget {
  final String docId;

  const KnockoutPlayersScreen({Key? key, required this.docId})
      : super(key: key);

  @override
  _KnockoutPlayersScreenState createState() => _KnockoutPlayersScreenState();
}

class _KnockoutPlayersScreenState extends State<KnockoutPlayersScreen> {
  String searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final tourneyDoc = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId);

    final joinedTeamsColl = tourneyDoc.collection('joinedTeams');
    final matchesColl     = tourneyDoc.collection('knockoutMatches');

    return Scaffold(

      body: StreamBuilder<QuerySnapshot>(
        stream: joinedTeamsColl.snapshots(),
        builder: (ctxTeams, teamSnap) {
          if (teamSnap.hasError) {
            return Center(child: Text('Error: ${teamSnap.error}'));
          }
          if (!teamSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          // 1) Build map of teamName → [playerName…]
          final Map<String, List<String>> teamPlayers = {};
          for (var doc in teamSnap.data!.docs) {
            final data = doc.data() as Map<String, dynamic>;
            final tName = (data['teamName'] as String?)?.trim() ?? '';
            final raw  = data['players'] as List<dynamic>? ?? [];
            if (tName.isEmpty) continue;

            teamPlayers[tName] = raw
                .cast<Map<String, dynamic>>()
                .map((m) => m['name'] as String)
                .toList();
          }

          return StreamBuilder<QuerySnapshot>(
            stream: matchesColl.snapshots(),
            builder: (ctxMatches, matchSnap) {
              if (matchSnap.hasError) {
                return Center(child: Text('Error: ${matchSnap.error}'));
              }
              if (!matchSnap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              // 2) Initialize stats[team][player] = {goals:0, assists:0}
              final stats = <String, Map<String, Map<String, int>>>{};
              teamPlayers.forEach((team, players) {
                stats[team] = {
                  for (var p in players) p: {'goals': 0, 'assists': 0}
                };
              });

              // 3) Tally every goalEvent in each match
              for (var doc in matchSnap.data!.docs) {
                final d = doc.data() as Map<String, dynamic>;
                final events = (d['goalEvents'] as List<dynamic>? ?? [])
                    .cast<Map<String, dynamic>>();

                for (var ev in events) {
                  final team   = ev['team']   as String? ?? '';
                  final scorer = ev['scorer'] as String? ?? '';
                  final assist = ev['assist'] as String?;

                  if (team.isEmpty || scorer.isEmpty) continue;

                  // increment goal
                  final gStat = stats[team]?[scorer];
                  if (gStat != null) {
                    gStat['goals'] = (gStat['goals'] ?? 0) + 1;
                  }

                  // increment assist if present
                  if (assist != null && assist.isNotEmpty) {
                    final aStat = stats[team]?[assist];
                    if (aStat != null) {
                      aStat['assists'] = (aStat['assists'] ?? 0) + 1;
                    }
                  }
                }
              }

              // 4) Filter by searchQuery
              final filtered = <String, Map<String, Map<String, int>>>{};
              stats.forEach((team, playerMap) {
                final teamMatch = team.toLowerCase().contains(searchQuery);
                final matches = playerMap.entries
                    .where((e) => e.key.toLowerCase().contains(searchQuery))
                    .toList();

                if (searchQuery.isEmpty || teamMatch) {
                  filtered[team] = playerMap;
                } else if (matches.isNotEmpty) {
                  filtered[team] = {
                    for (var e in matches) e.key: e.value,
                  };
                }
              });

              // 5) Build UI list: search bar + cards
              final items = <Widget>[
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search teams or players',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.grey[100],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) =>
                        setState(() => searchQuery = v.trim().toLowerCase()),
                  ),
                ),
              ];

              if (filtered.isEmpty) {
                items.add(const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: Text('No results found.')),
                ));
              } else {
                filtered.forEach((team, pm) {
                  items.add(Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                // CircleAvatar(
                                //   backgroundColor:
                                //       Theme.of(context).primaryColor,
                                //   child: Text(team[0].toUpperCase()),
                                // ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(team,
                                      style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (var e in pm.entries)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(e.key),
                                    Row(
                                      children: [
                                        Chip(
                                          avatar: const Icon(
                                            Icons.sports_soccer,
                                            size: 16,
                                            color: Colors.green,
                                          ),
                                          label: Text(
                                              '${e.value['goals'] ?? 0}'),
                                          backgroundColor:
                                              Colors.green.shade50,
                                        ),
                                        const SizedBox(width: 6),
                                        Chip(
                                          avatar: const Icon(
                                            Icons.handshake,
                                            size: 16,
                                            color: Colors.blue,
                                          ),
                                          label: Text(
                                              '${e.value['assists'] ?? 0}'),
                                          backgroundColor:
                                              Colors.blue.shade50,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ));
                });
              }

              return ListView(padding: EdgeInsets.zero, children: items);
            },
          );
        },
      ),
    );
  }
}