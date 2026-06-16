import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class KnockoutPlayersScreen extends StatefulWidget {
  final String docId;

  const KnockoutPlayersScreen({super.key, required this.docId});

  @override
  State<KnockoutPlayersScreen> createState() => _KnockoutPlayersScreenState();
}

enum _PlayersViewMode { overview, scorers, assists, teams }

class _KnockoutPlayersScreenState extends State<KnockoutPlayersScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  _PlayersViewMode _mode = _PlayersViewMode.overview;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);
  static const Color _danger = Color(0xFFFF1744);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetSearch() {
    setState(() {
      _searchQuery = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tourneyDoc = FirebaseFirestore.instance.collection('tournaments').doc(widget.docId);
    final joinedTeamsColl = tourneyDoc.collection('joinedTeams');
    final matchesColl = tourneyDoc.collection('knockoutMatches');

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Knockout Players',
          style: GoogleFonts.montserrat(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset search',
            onPressed: _resetSearch,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_bg, Color(0xFF091625), _bg],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: joinedTeamsColl.snapshots(),
          builder: (ctxTeams, teamSnap) {
            if (teamSnap.hasError) {
              return Center(
                child: Text(
                  'Error: ${teamSnap.error}',
                  style: GoogleFonts.montserrat(color: Colors.white70),
                ),
              );
            }
            if (!teamSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final teamPlayers = _buildTeamPlayers(teamSnap.data!.docs);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: matchesColl.snapshots(),
              builder: (ctxMatches, matchSnap) {
                if (matchSnap.hasError) {
                  return Center(
                    child: Text(
                      'Error: ${matchSnap.error}',
                      style: GoogleFonts.montserrat(color: Colors.white70),
                    ),
                  );
                }
                if (!matchSnap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final statsByTeam = _buildStats(teamPlayers, matchSnap.data!.docs);
                final allPlayers = _flatten(statsByTeam);
                final filteredPlayers = _filterPlayers(allPlayers);
                final topScorers = _topPlayers(filteredPlayers, byGoals: true);
                final topAssists = _topPlayers(filteredPlayers, byGoals: false);
                final totalGoals = filteredPlayers.fold<int>(0, (sum, p) => sum + p.goals);
                final totalAssists = filteredPlayers.fold<int>(0, (sum, p) => sum + p.assists);
                final totalPlayers = allPlayers.length;
                final totalTeams = teamPlayers.length;

                return RefreshIndicator(
                  color: _accent,
                  backgroundColor: _card,
                  onRefresh: () async {
                    await Future<void>.delayed(const Duration(milliseconds: 350));
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      _HeroCard(
                        totalTeams: totalTeams,
                        totalPlayers: totalPlayers,
                        totalGoals: totalGoals,
                        totalAssists: totalAssists,
                        accent: _accent,
                        gold: _gold,
                        danger: _danger,
                      ),
                      const SizedBox(height: 16),
                      _SearchBar(
                        controller: _searchController,
                        onChanged: (value) {
                          setState(() => _searchQuery = value.trim().toLowerCase());
                        },
                        accent: _accent,
                      ),
                      const SizedBox(height: 12),
                      _ModeChips(
                        mode: _mode,
                        onChanged: (mode) => setState(() => _mode = mode),
                        accent: _accent,
                        gold: _gold,
                        violet: _violet,
                      ),
                      const SizedBox(height: 16),
                      if (_mode == _PlayersViewMode.overview || _mode == _PlayersViewMode.scorers)
                        _SectionHeader(
                          title: 'Golden Boot Race',
                          subtitle: 'Top scorers are leading the tournament',
                          accent: _gold,
                        ),
                      if (_mode == _PlayersViewMode.overview || _mode == _PlayersViewMode.scorers) ...[
                        const SizedBox(height: 12),
                        _TopThreePodium(
                          players: topScorers,
                          accent: _gold,
                          secondary: _violet,
                          success: _success,
                        ),
                        const SizedBox(height: 12),
                        _LeaderboardCard(
                          title: 'Top Scorers',
                          subtitle: 'Goals first, then assists',
                          icon: Icons.sports_soccer,
                          accent: _gold,
                          children: topScorers.isEmpty
                              ? const [
                                  _EmptyStateLine(
                                    text: 'No goal data yet.',
                                    icon: Icons.hourglass_empty,
                                  ),
                                ]
                              : topScorers.take(10).toList().asMap().entries.map((entry) {
                                  final rank = entry.key + 1;
                                  final player = entry.value;
                                  return _RankTile(
                                    rank: rank,
                                    player: player,
                                    highlight: rank <= 3,
                                    accent: _gold,
                                    badgeLabel: '${player.goals} goals',
                                  );
                                }).toList(),
                        ),
                      ],
                      if (_mode == _PlayersViewMode.overview || _mode == _PlayersViewMode.assists) ...[
                        const SizedBox(height: 16),
                        _SectionHeader(
                          title: 'Playmaker Board',
                          subtitle: 'Most assists in the tournament',
                          accent: _violet,
                        ),
                        const SizedBox(height: 12),
                        _LeaderboardCard(
                          title: 'Top Assists',
                          subtitle: 'Passing masters and creators',
                          icon: Icons.handshake_outlined,
                          accent: _violet,
                          children: topAssists.isEmpty
                              ? const [
                                  _EmptyStateLine(
                                    text: 'No assist data yet.',
                                    icon: Icons.hourglass_empty,
                                  ),
                                ]
                              : topAssists.take(10).toList().asMap().entries.map((entry) {
                                  final rank = entry.key + 1;
                                  final player = entry.value;
                                  return _RankTile(
                                    rank: rank,
                                    player: player,
                                    highlight: rank <= 3,
                                    accent: _violet,
                                    badgeLabel: '${player.assists} assists',
                                  );
                                }).toList(),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (_mode == _PlayersViewMode.overview || _mode == _PlayersViewMode.teams)
                        _SectionHeader(
                          title: 'Team Boards',
                          subtitle: 'Tap a team to expand the player stats',
                          accent: _accent,
                        ),
                      if (_mode == _PlayersViewMode.overview || _mode == _PlayersViewMode.teams) ...[
                        const SizedBox(height: 12),
                        if (_filteredTeams(statsByTeam).isEmpty)
                          _EmptyStateCard(
                            title: 'No results found',
                            subtitle: 'Try a different search term or switch the view mode.',
                            accent: _accent,
                          )
                        else
                          ..._filteredTeams(statsByTeam).entries.map((entry) {
                            final team = entry.key;
                            final players = entry.value;
                            final teamGoals = players.fold<int>(0, (sum, p) => sum + p.goals);
                            final teamAssists = players.fold<int>(0, (sum, p) => sum + p.assists);

                            final visiblePlayers = players.where((p) => _matchesQuery(p)).toList()
                              ..sort((a, b) {
                                final cmp = b.goals.compareTo(a.goals);
                                if (cmp != 0) return cmp;
                                final cmp2 = b.assists.compareTo(a.assists);
                                if (cmp2 != 0) return cmp2;
                                return a.name.toLowerCase().compareTo(b.name.toLowerCase());
                              });

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _TeamExpansionCard(
                                teamName: team,
                                players: visiblePlayers,
                                accent: _accent,
                                gold: _gold,
                                teamGoals: teamGoals,
                                teamAssists: teamAssists,
                              ),
                            );
                          }),
                      ],
                      if (_mode == _PlayersViewMode.scorers && topScorers.isEmpty)
                        _EmptyStateCard(
                          title: 'No scorers yet',
                          subtitle: 'Once goals are logged, the leaderboard will appear here.',
                          accent: _gold,
                        ),
                      if (_mode == _PlayersViewMode.assists && topAssists.isEmpty)
                        _EmptyStateCard(
                          title: 'No assists yet',
                          subtitle: 'Once goal assists are logged, the leaderboard will appear here.',
                          accent: _violet,
                        ),
                      const SizedBox(height: 80),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Map<String, List<String>> _buildTeamPlayers(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final Map<String, List<String>> teamPlayers = {};

    for (final doc in docs) {
      final data = doc.data();
      final tName = (data['teamName'] ?? '').toString().trim();
      final raw = data['players'] as List<dynamic>? ?? [];
      if (tName.isEmpty) continue;

      final players = <String>[];
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty) players.add(name);
        } else if (item is Map) {
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty) players.add(name);
        }
      }

      players.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      teamPlayers[tName] = players;
    }

    return teamPlayers;
  }

  Map<String, List<_PlayerStat>> _buildStats(
    Map<String, List<String>> teamPlayers,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matchDocs,
  ) {
    final stats = <String, Map<String, _PlayerStat>>{};

    teamPlayers.forEach((team, players) {
      stats[team] = {
        for (final player in players) player: _PlayerStat(team: team, name: player),
      };
    });

    for (final doc in matchDocs) {
      final d = doc.data();
      final eventsRaw = (d['goalEvents'] as List<dynamic>? ?? []);

      for (final evRaw in eventsRaw) {
        if (evRaw is! Map) continue;
        final ev = Map<String, dynamic>.from(evRaw);
        final team = (ev['team'] ?? '').toString().trim();
        final scorer = (ev['scorer'] ?? '').toString().trim();
        final assist = (ev['assist'] ?? '').toString().trim();

        if (team.isEmpty || scorer.isEmpty) continue;

        final scorerStat = stats[team]?[scorer];
        if (scorerStat != null) {
          scorerStat.goals += 1;
          scorerStat.goalInvolvements += 1;
        }

        if (assist.isNotEmpty) {
          final assistStat = stats[team]?[assist];
          if (assistStat != null) {
            assistStat.assists += 1;
            assistStat.goalInvolvements += 1;
          }
        }
      }
    }

    return stats.map((team, playerMap) => MapEntry(team, playerMap.values.toList()));
  }

  List<_PlayerStat> _flatten(Map<String, List<_PlayerStat>> statsByTeam) {
    final out = <_PlayerStat>[];
    for (final entry in statsByTeam.entries) {
      out.addAll(entry.value);
    }
    return out;
  }

  List<_PlayerStat> _filterPlayers(List<_PlayerStat> players) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return players;
    return players.where((p) => _matchesQuery(p)).toList();
  }

  bool _matchesQuery(_PlayerStat player) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return player.name.toLowerCase().contains(q) || player.team.toLowerCase().contains(q);
  }

  Map<String, List<_PlayerStat>> _filteredTeams(Map<String, List<_PlayerStat>> statsByTeam) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return statsByTeam;

    final result = <String, List<_PlayerStat>>{};
    statsByTeam.forEach((team, players) {
      final filtered = players.where((p) => _matchesQuery(p)).toList();
      if (team.toLowerCase().contains(q) || filtered.isNotEmpty) {
        result[team] = filtered;
      }
    });
    return result;
  }

  List<_PlayerStat> _topPlayers(List<_PlayerStat> players, {required bool byGoals}) {
    final sorted = [...players];
    sorted.sort((a, b) {
      final primary = byGoals ? b.goals.compareTo(a.goals) : b.assists.compareTo(a.assists);
      if (primary != 0) return primary;
      final secondary = byGoals ? b.assists.compareTo(a.assists) : b.goals.compareTo(a.goals);
      if (secondary != 0) return secondary;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }
}

class _PlayerStat {
  final String team;
  final String name;
  int goals;
  int assists;
  int goalInvolvements;

  _PlayerStat({
    required this.team,
    required this.name,
    this.goals = 0,
    this.assists = 0,
    this.goalInvolvements = 0,
  });

  double get rating => (goals * 2.0) + (assists * 1.5) + (goalInvolvements * 0.25);

  String get shortName {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || name.trim().isEmpty) return '-';
    if (parts.length == 1) return parts.first;
    return '${parts.first} ${parts.last[0]}.';
  }
}

class _HeroCard extends StatelessWidget {
  final int totalTeams;
  final int totalPlayers;
  final int totalGoals;
  final int totalAssists;
  final Color accent;
  final Color gold;
  final Color danger;

  const _HeroCard({
    required this.totalTeams,
    required this.totalPlayers,
    required this.totalGoals,
    required this.totalAssists,
    required this.accent,
    required this.gold,
    required this.danger,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF101C2C), Color(0xFF0B1624)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [gold.withOpacity(0.26), accent.withOpacity(0.08)],
                  ),
                ),
                child: const Icon(Icons.emoji_events_outlined, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Player Analytics',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 28,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Goals, assists, team boards and leaderboards in one place.',
                      style: GoogleFonts.montserrat(
                        fontSize: 12.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _HeroStatChip(label: 'Teams', value: '$totalTeams', icon: Icons.groups_rounded, color: accent),
              _HeroStatChip(label: 'Players', value: '$totalPlayers', icon: Icons.person_outline, color: gold),
              _HeroStatChip(label: 'Goals', value: '$totalGoals', icon: Icons.sports_soccer, color: danger),
              _HeroStatChip(label: 'Assists', value: '$totalAssists', icon: Icons.handshake_outlined, color: _violetColor),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStatChip extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _HeroStatChip({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: GoogleFonts.bebasNeue(
                  fontSize: 24,
                  color: Colors.white,
                  height: 0.95,
                ),
              ),
              Text(
                label,
                style: GoogleFonts.montserrat(
                  fontSize: 10.5,
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SearchBar extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final Color accent;

  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.accent,
  });

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      onChanged: widget.onChanged,
      style: GoogleFonts.montserrat(color: Colors.white),
      decoration: InputDecoration(
        hintText: 'Search teams or players',
        hintStyle: GoogleFonts.montserrat(color: Colors.white38),
        prefixIcon: Icon(Icons.search, color: widget.accent),
        suffixIcon: widget.controller.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close, color: Colors.white54),
                onPressed: () {
                  widget.controller.clear();
                  widget.onChanged('');
                  setState(() {});
                },
              )
            : null,
        filled: true,
        fillColor: const Color(0xFF0F1A2A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: widget.accent, width: 1.3),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}

class _ModeChips extends StatelessWidget {
  final _PlayersViewMode mode;
  final ValueChanged<_PlayersViewMode> onChanged;
  final Color accent;
  final Color gold;
  final Color violet;

  const _ModeChips({
    required this.mode,
    required this.onChanged,
    required this.accent,
    required this.gold,
    required this.violet,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _chip('Overview', _PlayersViewMode.overview, Icons.dashboard_outlined, accent),
        _chip('Top Scorers', _PlayersViewMode.scorers, Icons.sports_soccer, gold),
        _chip('Top Assists', _PlayersViewMode.assists, Icons.handshake_outlined, violet),
        _chip('Teams', _PlayersViewMode.teams, Icons.groups_rounded, Colors.white70),
      ],
    );
  }

  Widget _chip(String label, _PlayersViewMode value, IconData icon, Color color) {
    final selected = mode == value;
    return ChoiceChip(
      selected: selected,
      label: Text(
        label,
        style: GoogleFonts.montserrat(
          fontWeight: FontWeight.w700,
          color: selected ? Colors.black : Colors.white,
        ),
      ),
      avatar: Icon(icon, size: 16, color: selected ? Colors.black : color),
      selectedColor: color.withOpacity(0.92),
      backgroundColor: const Color(0xFF0F1A2A),
      side: BorderSide(
        color: selected ? color : Colors.white.withOpacity(0.08),
      ),
      onSelected: (_) => onChanged(value),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 22,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: GoogleFonts.montserrat(
            color: Colors.white70,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _LeaderboardCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final List<Widget> children;

  const _LeaderboardCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withOpacity(0.14),
                  border: Border.all(color: accent.withOpacity(0.18)),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 26,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _RankTile extends StatelessWidget {
  final int rank;
  final _PlayerStat player;
  final bool highlight;
  final Color accent;
  final String badgeLabel;

  const _RankTile({
    required this.rank,
    required this.player,
    required this.highlight,
    required this.accent,
    required this.badgeLabel,
  });

  Color get _rankColor {
    if (rank == 1) return const Color(0xFFFFD54F);
    if (rank == 2) return const Color(0xFFC0C0C0);
    if (rank == 3) return const Color(0xFFCD7F32);
    return accent;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlight ? _rankColor.withOpacity(0.10) : Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _rankColor.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _rankColor.withOpacity(0.16),
            ),
            child: Text(
              '$rank',
              style: GoogleFonts.bebasNeue(
                color: Colors.white,
                fontSize: 20,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  player.team,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    color: Colors.white70,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Text(
              badgeLabel,
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopThreePodium extends StatelessWidget {
  final List<_PlayerStat> players;
  final Color accent;
  final Color secondary;
  final Color success;

  const _TopThreePodium({
    required this.players,
    required this.accent,
    required this.secondary,
    required this.success,
  });

  @override
  Widget build(BuildContext context) {
    if (players.isEmpty) {
      return _EmptyStateCard(
        title: 'No leaderboard yet',
        subtitle: 'Once matches are played, the podium will appear here.',
        accent: accent,
      );
    }

    final top = players.take(3).toList();
    final first = top.isNotEmpty ? top[0] : null;
    final second = top.length > 1 ? top[1] : null;
    final third = top.length > 2 ? top[2] : null;

    return Row(
      children: [
        Expanded(
          child: _PodiumCard(
            place: 2,
            player: second,
            accent: secondary,
            height: 142,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _PodiumCard(
            place: 1,
            player: first,
            accent: const Color(0xFFFFD54F),
            height: 164,
            isWinner: true,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _PodiumCard(
            place: 3,
            player: third,
            accent: success,
            height: 132,
          ),
        ),
      ],
    );
  }
}

class _PodiumCard extends StatelessWidget {
  final int place;
  final _PlayerStat? player;
  final Color accent;
  final double height;
  final bool isWinner;

  const _PodiumCard({
    required this.place,
    required this.player,
    required this.accent,
    required this.height,
    this.isWinner = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: accent.withOpacity(0.12),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withOpacity(0.18),
            ),
            child: Center(
              child: Text(
                '$place',
                style: GoogleFonts.bebasNeue(
                  color: Colors.white,
                  fontSize: 20,
                ),
              ),
            ),
          ),
          const Spacer(),
          Text(
            player?.shortName ?? '-',
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            player == null ? 'No data' : '${player!.goals} G',
            style: GoogleFonts.bebasNeue(
              color: Colors.white70,
              fontSize: isWinner ? 24 : 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamExpansionCard extends StatelessWidget {
  final String teamName;
  final List<_PlayerStat> players;
  final Color accent;
  final Color gold;
  final int teamGoals;
  final int teamAssists;

  const _TeamExpansionCard({
    required this.teamName,
    required this.players,
    required this.accent,
    required this.gold,
    required this.teamGoals,
    required this.teamAssists,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          maintainState: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          iconColor: gold,
          collapsedIconColor: gold,
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withOpacity(0.14),
                ),
                child: Icon(Icons.groups_rounded, color: accent, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      teamName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.montserrat(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${players.length} players',
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MiniChip(label: '$teamGoals Goals', color: gold),
                _MiniChip(label: '$teamAssists Assists', color: accent),
              ],
            ),
          ),
          children: players.isEmpty
              ? const [
                  _EmptyStateLine(
                    text: 'No player stats match this filter.',
                    icon: Icons.search_off,
                  ),
                ]
              : [
                  const SizedBox(height: 10),
                  ...players.map(
                    (player) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _PlayerCard(
                        player: player,
                        accent: accent,
                        gold: gold,
                      ),
                    ),
                  ),
                ],
        ),
      ),
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final _PlayerStat player;
  final Color accent;
  final Color gold;

  const _PlayerCard({
    required this.player,
    required this.accent,
    required this.gold,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      player.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.montserrat(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      player.team,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _MiniChip(label: 'Rating ${player.rating.toStringAsFixed(1)}', color: gold),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MiniChip(label: '${player.goals} Goals', color: accent),
              _MiniChip(label: '${player.assists} Assists', color: _violetColor),
              _MiniChip(label: '${player.goalInvolvements} Involvement', color: const Color(0xFF00E676)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Text(
        label,
        style: GoogleFonts.montserrat(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;

  const _EmptyStateCard({
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xFF101C2C).withOpacity(0.92),
        border: Border.all(color: accent.withOpacity(0.14)),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withOpacity(0.14),
            ),
            child: Icon(Icons.hourglass_empty, color: accent, size: 24),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: GoogleFonts.bebasNeue(
              color: Colors.white,
              fontSize: 26,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              color: Colors.white70,
              fontSize: 12.3,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStateLine extends StatelessWidget {
  final String text;
  final IconData icon;

  const _EmptyStateLine({required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: Colors.white54, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.montserrat(
                color: Colors.white70,
                fontSize: 12.3,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const Color _violetColor = Color(0xFF7C4DFF);
