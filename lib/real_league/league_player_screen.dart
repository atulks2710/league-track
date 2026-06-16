import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

class LeaguePlayersScreen extends StatefulWidget {
  final String tournamentId;

  const LeaguePlayersScreen({
    super.key,
    required this.tournamentId,
  });

  @override
  State<LeaguePlayersScreen> createState() => _LeaguePlayersScreenState();
}

class _LeaguePlayersScreenState extends State<LeaguePlayersScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<TeamPlayers> _allTeams = [];
  List<TeamPlayers> _filteredTeams = [];

  StreamSubscription<QuerySnapshot>? _teamsSub;
  bool _loading = true;
  late final AnimationController _pulseController;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);
  static const Color _danger = Color(0xFFFF1744);

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
    _listenToTeams();
  }

  @override
  void dispose() {
    _teamsSub?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _scrollController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _listenToTeams() {
    final teamsRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('joinedTeams');

    _teamsSub = teamsRef.snapshots().listen(
      (snapshot) {
        final teams = <TeamPlayers>[];

        for (final doc in snapshot.docs) {
          final data = doc.data() as Map<String, dynamic>;

          final rawPlayers = data['players'] as List<dynamic>? ?? [];
          final players = rawPlayers.map((p) {
            final map = p as Map<String, dynamic>;
            return PlayerStats(
              name: map['name']?.toString() ?? 'Unknown',
              goals: _safeInt(map['goals']),
            );
          }).toList();

          players.sort((a, b) => b.goals.compareTo(a.goals));

          teams.add(
            TeamPlayers(
              teamId: doc.id,
              teamName: data['teamName']?.toString() ?? 'Unknown Team',
              players: players,
            ),
          );
        }

        teams.sort((a, b) {
          final aGoals = a.totalGoals;
          final bGoals = b.totalGoals;
          if (bGoals != aGoals) return bGoals.compareTo(aGoals);
          return a.teamName.toLowerCase().compareTo(b.teamName.toLowerCase());
        });

        _allTeams
          ..clear()
          ..addAll(teams);

        _applyFilter(_searchController.text);
        if (mounted) {
          setState(() => _loading = false);
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() => _loading = false);
        }
      },
    );
  }

  void _onSearchChanged() {
    _applyFilter(_searchController.text);
  }

  void _applyFilter(String query) {
    final lower = query.trim().toLowerCase();

    if (lower.isEmpty) {
      _filteredTeams = List.from(_allTeams);
      if (mounted) setState(() {});
      return;
    }

    final result = <TeamPlayers>[];

    for (final team in _allTeams) {
      final teamMatches = team.teamName.toLowerCase().contains(lower);
      final matchedPlayers = team.players
          .where((p) => p.name.toLowerCase().contains(lower))
          .toList();

      if (teamMatches) {
        result.add(team);
      } else if (matchedPlayers.isNotEmpty) {
        result.add(
          TeamPlayers(
            teamId: team.teamId,
            teamName: team.teamName,
            players: matchedPlayers
              ..sort((a, b) => b.goals.compareTo(a.goals)),
          ),
        );
      }
    }

    _filteredTeams = result;
    if (mounted) setState(() {});
  }

  int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  List<PlayerStats> get _globalTopScorers {
    final players = <PlayerStats>[];

    for (final team in _allTeams) {
      for (final player in team.players) {
        players.add(player.copyWith(teamName: team.teamName));
      }
    }

    players.sort((a, b) {
      if (b.goals != a.goals) return b.goals.compareTo(a.goals);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return players;
  }

  int get _teamCount => _allTeams.length;

  int get _playerCount =>
      _allTeams.fold<int>(0, (sum, team) => sum + team.players.length);

  int get _totalGoals =>
      _allTeams.fold<int>(0, (sum, team) => sum + team.totalGoals);

  Widget _glowBlob({required double size, required Color color}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color,
            blurRadius: 90,
            spreadRadius: 28,
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.96),
            const Color(0xFF0B1624).withOpacity(0.96),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.30),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(
              top: -34,
              right: -34,
              child: _glowBlob(size: 110, color: _accent.withOpacity(0.12)),
            ),
            Positioned(
              left: -34,
              bottom: -34,
              child: _glowBlob(size: 110, color: _gold.withOpacity(0.10)),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        _accent.withOpacity(0.32),
                        _accent.withOpacity(0.08),
                      ],
                    ),
                    border: Border.all(color: _accent.withOpacity(0.18)),
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Players & Goals',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.bebasNeue(
                          fontSize: 34,
                          height: 0.95,
                          letterSpacing: 1.4,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Search teams, track scorers, and view goal leaders.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.montserrat(
                          color: Colors.white70,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 420.ms).slideY(
          begin: -0.06,
          end: 0,
          duration: 420.ms,
          curve: Curves.easeOutCubic,
        );
  }

  Widget _searchBar() {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2C).withOpacity(0.95),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: TextField(
        controller: _searchController,
        style: GoogleFonts.montserrat(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: 'Search team or player...',
          hintStyle: GoogleFonts.montserrat(
            color: Colors.white54,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: const Icon(Icons.search, color: _accent),
          filled: true,
          fillColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _topScorersSection() {
    final topScorers = _globalTopScorers.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.95),
            const Color(0xFF0B1624).withOpacity(0.95),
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
                width: 5,
                height: 22,
                decoration: BoxDecoration(
                  color: _gold,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Top Scorers',
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...List.generate(topScorers.length, (index) {
            final player = topScorers[index];
            return Padding(
              padding: EdgeInsets.only(bottom: index == topScorers.length - 1 ? 0 : 10),
              child: _topScorerTile(index + 1, player),
            );
          }),
        ],
      ),
    );
  }

  Widget _topScorerTile(int rank, PlayerStats player) {
    final badgeColor = rank == 1
        ? _gold
        : rank == 2
            ? _accent
            : rank == 3
                ? _violet
                : _success;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [badgeColor.withOpacity(0.26), Colors.transparent],
              ),
            ),
            child: Center(
              child: Text(
                '$rank',
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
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
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  player.teamName ?? 'Team',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 11.5,
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: badgeColor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: badgeColor.withOpacity(0.22)),
            ),
            child: Text(
              '${player.goals} goals',
              style: GoogleFonts.montserrat(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 320.ms).slideY(
          begin: 0.04,
          end: 0,
          duration: 320.ms,
        );
  }

  Widget _playerTile(PlayerStats player) {
    final isTopScorer = player.goals > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isTopScorer ? _gold.withOpacity(0.16) : Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.person,
              color: isTopScorer ? _gold : Colors.white70,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.montserrat(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isTopScorer ? _success.withOpacity(0.14) : Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Text(
              '${player.goals} goals',
              style: GoogleFonts.montserrat(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamCard(TeamPlayers team) {
    final totalGoals = team.totalGoals;
    final playerCount = team.players.length;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.95),
            const Color(0xFF0B1624).withOpacity(0.95),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.22),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ExpansionTile(
          collapsedIconColor: Colors.white70,
          iconColor: _gold,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Text(
            team.teamName,
            style: GoogleFonts.montserrat(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: Colors.white,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$playerCount player${playerCount == 1 ? '' : 's'} • $totalGoals goal${totalGoals == 1 ? '' : 's'}',
              style: GoogleFonts.montserrat(
                color: Colors.white70,
                fontSize: 12,
              ),
            ),
          ),
          children: [
            if (team.players.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'No players added yet',
                  style: GoogleFonts.montserrat(
                    color: Colors.white60,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else
              Column(
                children: List.generate(team.players.length, (index) {
                  final player = team.players[index];
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index == team.players.length - 1 ? 0 : 10,
                    ),
                    child: _playerTile(player),
                  );
                }),
              ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 320.ms).slideY(
          begin: 0.04,
          end: 0,
          duration: 320.ms,
        );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: _card.withOpacity(0.95),
            border: Border.all(color: _accent.withOpacity(0.14)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [_accent.withOpacity(0.24), Colors.transparent],
                  ),
                ),
                child: const Icon(Icons.people_outline, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 14),
              Text(
                'No players found yet',
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Joined teams will appear here with their players and goal stats.',
                textAlign: TextAlign.center,
                style: GoogleFonts.montserrat(
                  fontSize: 12.8,
                  height: 1.45,
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoMatchState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: _card.withOpacity(0.95),
            border: Border.all(color: _gold.withOpacity(0.14)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [_gold.withOpacity(0.24), Colors.transparent],
                  ),
                ),
                child: const Icon(Icons.search_off, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 14),
              Text(
                'No matching teams or players',
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Try another search term.',
                textAlign: TextAlign.center,
                style: GoogleFonts.montserrat(
                  fontSize: 12.8,
                  height: 1.45,
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _allTeams.isEmpty
            ? _buildEmptyState()
            : _filteredTeams.isEmpty
                ? _buildNoMatchState()
                : ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (_globalTopScorers.isNotEmpty) ...[
                        _topScorersSection(),
                        const SizedBox(height: 12),
                      ],
                      ..._filteredTeams.map(_buildTeamCard),
                    ],
                  );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.10,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_bg, Color(0xFF091625), _bg],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -50,
            right: -60,
            child: _glowBlob(size: 180, color: _accent.withOpacity(0.14)),
          ),
          Positioned(
            top: 120,
            left: -50,
            child: _glowBlob(size: 140, color: _gold.withOpacity(0.12)),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  _header(),
                  _searchBar(),
                  const SizedBox(height: 14),
                  Expanded(child: _content()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TeamPlayers {
  final String teamId;
  final String teamName;
  final List<PlayerStats> players;

  TeamPlayers({
    required this.teamId,
    required this.teamName,
    required this.players,
  });

  int get totalGoals => players.fold<int>(0, (sum, p) => sum + p.goals);
}

class PlayerStats {
  final String name;
  final int goals;
  final String? teamName;

  PlayerStats({
    required this.name,
    required this.goals,
    this.teamName,
  });

  PlayerStats copyWith({
    String? name,
    int? goals,
    String? teamName,
  }) {
    return PlayerStats(
      name: name ?? this.name,
      goals: goals ?? this.goals,
      teamName: teamName ?? this.teamName,
    );
  }
}
