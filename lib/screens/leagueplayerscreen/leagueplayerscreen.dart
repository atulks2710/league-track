import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Displays all joined teams and their players (with goals scored),
/// plus a search bar to filter by team or player name.
class LeaguePlayersScreen extends StatefulWidget {
  final String tournamentId;

  const LeaguePlayersScreen({
    Key? key,
    required this.tournamentId,
  }) : super(key: key);

  @override
  _LeaguePlayersScreenState createState() => _LeaguePlayersScreenState();
}

class _LeaguePlayersScreenState extends State<LeaguePlayersScreen> {
  final TextEditingController _searchController = TextEditingController();
  final List<TeamPlayers> _allTeams = [];
  List<TeamPlayers> _filteredTeams = [];
  StreamSubscription<QuerySnapshot>? _teamsSub;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);

    // Listen for joinedTeams updates
    final teamsRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('joinedTeams');

    _teamsSub = teamsRef.snapshots().listen((snapshot) {
      _allTeams.clear();
      for (var doc in snapshot.docs) {
        final data = doc.data()! as Map<String, dynamic>;
        final playersRaw = data['players'] as List<dynamic>? ?? [];
        final players = playersRaw.map((p) {
          return PlayerStats(
            name: p['name'] as String,
            goals: (p['goals'] as int?) ?? 0,
          );
        }).toList();

        _allTeams.add(TeamPlayers(
          teamId: doc.id,
          teamName: data['teamName'] as String? ?? 'Unknown',
          players: players,
        ));
      }
      _filterTeams(_searchController.text);
    });
  }

  void _onSearchChanged() {
    _filterTeams(_searchController.text);
  }

  void _filterTeams(String query) {
    final lower = query.trim().toLowerCase();
    if (lower.isEmpty) {
      setState(() => _filteredTeams = List.from(_allTeams));
      return;
    }

    final List<TeamPlayers> result = [];
    for (var team in _allTeams) {
      final teamMatches = team.teamName.toLowerCase().contains(lower);
      final matchedPlayers = team.players
          .where((p) => p.name.toLowerCase().contains(lower))
          .toList();

      if (teamMatches) {
        // include all players if team name matches
        result.add(team);
      } else if (matchedPlayers.isNotEmpty) {
        // include only matching players
        result.add(TeamPlayers(
          teamId: team.teamId,
          teamName: team.teamName,
          players: matchedPlayers,
        ));
      }
    }

    setState(() => _filteredTeams = result);
  }

  @override
  void dispose() {
    _teamsSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // no AppBar
      body: SafeArea(
        child: Column(
          children: [
            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search team or player...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                ),
              ),
            ),

            // List of teams & players
            Expanded(
              child: _filteredTeams.isEmpty
                  ? const Center(child: Text('No matching teams or players'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _filteredTeams.length,
                      itemBuilder: (ctx, index) {
                        final team = _filteredTeams[index];
                        return _TeamSection(team: team);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamSection extends StatelessWidget {
  final TeamPlayers team;

  const _TeamSection({Key? key, required this.team}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: Text(
        team.teamName,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
      children: team.players.map((p) {
        return ListTile(
          title: Text(p.name),
          trailing: Text(
            '${p.goals} goals',
            style: const TextStyle(fontSize: 14, color: Colors.black54),
          ),
        );
      }).toList(),
    );
  }
}

/// Holds one team's list of players
class TeamPlayers {
  final String teamId;
  final String teamName;
  final List<PlayerStats> players;

  TeamPlayers({
    required this.teamId,
    required this.teamName,
    required this.players,
  });
}

/// Holds an individual player's stats
class PlayerStats {
  final String name;
  final int goals;

  PlayerStats({
    required this.name,
    required this.goals,
  });
}