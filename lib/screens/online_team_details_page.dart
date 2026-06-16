import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class TeamDetailsPage extends StatelessWidget {
  final String tournamentId;
  final String teamName;

  const TeamDetailsPage({
    super.key,
    required this.tournamentId,
    required this.teamName,
  });

  static const Color _bg1 = Color(0xFFEAF8FF);
  static const Color _bg2 = Color(0xFFDDEBFF);
  static const Color _bg3 = Color(0xFFE9DDFF);

  static const Color _sky = Color(0xFF38BDF8);
  static const Color _ink = Color(0xFF1F3B57);
  static const Color _inkSoft = Color(0xFF55708A);

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _normalizeText(dynamic value) {
    return (value ?? '').toString().trim();
  }

  String _teamKey(String teamName) {
    final key = teamName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return key.isEmpty ? 'team_${DateTime.now().millisecondsSinceEpoch}' : key;
  }

  String _teamNameFromParticipant(Map<String, dynamic> data) {
    final teamName = (data['teamName'] ?? '').toString().trim();
    if (teamName.isNotEmpty) return teamName;

    final name = (data['name'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;

    final userId = (data['userId'] ?? '').toString().trim();
    if (userId.isNotEmpty) return userId;

    return 'Team';
  }

  String _teamLogoFromParticipant(Map<String, dynamic> data) {
    final logo = (data['teamLogoUrl'] ??
            data['logoUrl'] ??
            data['teamLogo'] ??
            data['logo'] ??
            '')
        .toString()
        .trim();
    return logo;
  }

  Widget _teamAvatar(String? logoUrl) {
    final url = (logoUrl ?? '').trim();

    if (url.isEmpty ||
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      return Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Icon(
          Icons.sports_soccer_rounded,
          color: _sky,
          size: 40,
        ),
      );
    }

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        image: DecorationImage(
          image: NetworkImage(url),
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _summaryCard({
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              color: _inkSoft,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    final s = status.toLowerCase();
    Color bg;
    Color fg;
    String text;

    if (s == 'completed' || s == 'finished') {
      bg = const Color(0xFFD1FAE5);
      fg = const Color(0xFF16A34A);
      text = 'Completed ✅';
    } else if (s == 'live' || s == 'ongoing') {
      bg = const Color(0xFFDDF4FF);
      fg = const Color(0xFF0EA5E9);
      text = 'Live 🔴';
    } else if (s == 'pending_verification' || s == 'pending') {
      bg = const Color(0xFFFFF7CC);
      fg = const Color(0xFFB45309);
      text = 'Pending ⏳';
    } else if (s == 'disputed') {
      bg = const Color(0xFFFFE4E6);
      fg = const Color(0xFFDC2626);
      text = 'Disputed ⚠️';
    } else {
      bg = const Color(0xFFEDE9FE);
      fg = const Color(0xFF7C3AED);
      text = 'Upcoming';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg1,
      appBar: AppBar(
        title: Text(
          teamName,
          style: const TextStyle(color: _ink),
        ),
        backgroundColor: Colors.white.withOpacity(0.95),
        foregroundColor: _ink,
        centerTitle: true,
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_bg1, _bg2, _bg3],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('online_tournaments')
              .doc(tournamentId)
              .collection('participants')
              .snapshots(),
          builder: (context, participantsSnapshot) {
            final participants = participantsSnapshot.data?.docs ?? [];

            String? teamLogo;
            for (final p in participants) {
              final data = p.data();
              final name = _teamNameFromParticipant(data);
              if (_teamKey(name) == _teamKey(teamName)) {
                teamLogo = _teamLogoFromParticipant(data);
                break;
              }
            }

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('online_tournaments')
                  .doc(tournamentId)
                  .collection('standings')
                  .snapshots(),
              builder: (context, standingsSnapshot) {
                final standings = standingsSnapshot.data?.docs ?? [];
                Map<String, dynamic>? standingRow;

                for (final doc in standings) {
                  final data = doc.data();
                  final rowName = (data['teamName'] ?? '').toString();
                  if (_teamKey(rowName) == _teamKey(teamName)) {
                    standingRow = data;
                    break;
                  }
                }

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('online_tournaments')
                      .doc(tournamentId)
                      .collection('matches')
                      .snapshots(),
                  builder: (context, matchesSnapshot) {
                    final matches = matchesSnapshot.data?.docs ?? [];

                    final teamMatches = matches.where((doc) {
                      final data = doc.data();
                      final home = _normalizeText(data['homeTeam'] ?? data['teamA']);
                      final away = _normalizeText(data['awayTeam'] ?? data['teamB']);
                      final key = _teamKey(teamName);
                      return _teamKey(home) == key || _teamKey(away) == key;
                    }).toList();

                    teamMatches.sort((a, b) {
                      final aDay = _toInt(a.data()['matchday']);
                      final bDay = _toInt(b.data()['matchday']);
                      if (aDay != bDay) return aDay.compareTo(bDay);

                      final aTime = a.data()['createdAt'];
                      final bTime = b.data()['createdAt'];
                      final aMs = aTime is Timestamp ? aTime.millisecondsSinceEpoch : 0;
                      final bMs = bTime is Timestamp ? bTime.millisecondsSinceEpoch : 0;
                      if (aMs != bMs) return aMs.compareTo(bMs);

                      return a.id.compareTo(b.id);
                    });

                    final played = _toInt(standingRow?['played']);
                    final win = _toInt(standingRow?['win']);
                    final draw = _toInt(standingRow?['draw']);
                    final loss = _toInt(standingRow?['loss']);
                    final gf = _toInt(standingRow?['gf']);
                    final ga = _toInt(standingRow?['ga']);
                    final gd = _toInt(standingRow?['gd']);
                    final points = _toInt(standingRow?['points']);

                    final completed = teamMatches
                        .where((m) {
                          final s = (m.data()['status'] ?? '').toString().toLowerCase();
                          return s == 'completed' || s == 'finished';
                        })
                        .length;

                    final upcoming = teamMatches.length - completed;

                    return SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFE0F2FE),
                                    Color(0xFFE9D5FF),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: _sky.withOpacity(0.16)),
                              ),
                              child: Row(
                                children: [
                                  _teamAvatar(teamLogo),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'TEAM DETAILS',
                                          style: TextStyle(
                                            color: Color(0xFF4B6B88),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1.2,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          teamName,
                                          style: const TextStyle(
                                            color: _ink,
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        _statusChip(
                                          (standingRow?['status'] ?? 'upcoming')
                                              .toString(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            GridView.count(
                              crossAxisCount: 3,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 1.15,
                              children: [
                                _summaryCard(title: 'P', value: '$played', accent: _sky),
                                _summaryCard(title: 'W', value: '$win', accent: const Color(0xFF16A34A)),
                                _summaryCard(title: 'D', value: '$draw', accent: const Color(0xFFB45309)),
                                _summaryCard(title: 'L', value: '$loss', accent: const Color(0xFFDC2626)),
                                _summaryCard(title: 'GF', value: '$gf', accent: const Color(0xFF7C3AED)),
                                _summaryCard(title: 'GA', value: '$ga', accent: const Color(0xFF0EA5E9)),
                                _summaryCard(title: 'GD', value: '$gd', accent: const Color(0xFF1D4ED8)),
                                _summaryCard(title: 'PTS', value: '$points', accent: const Color(0xFF16A34A)),
                                _summaryCard(title: 'Matches', value: '${teamMatches.length}', accent: const Color(0xFF7C3AED)),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Text(
                                  'Matches',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'Completed: $completed  •  Upcoming: $upcoming',
                                  style: TextStyle(
                                    color: _inkSoft,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (teamMatches.isEmpty)
                              Center(
                                child: Text(
                                  'No matches yet',
                                  style: TextStyle(color: _inkSoft),
                                ),
                              )
                            else
                              ...teamMatches.map((doc) {
                                final data = doc.data();
                                final home =
                                    _normalizeText(data['homeTeam'] ?? data['teamA']);
                                final away =
                                    _normalizeText(data['awayTeam'] ?? data['teamB']);
                                final scoreA =
                                    (data['scoreA'] ?? 0).toString();
                                final scoreB =
                                    (data['scoreB'] ?? 0).toString();
                                final status =
                                    (data['status'] ?? 'upcoming').toString();

                                final opponent = _teamKey(home) == _teamKey(teamName)
                                    ? away
                                    : home;

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.92),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: _sky.withOpacity(0.16)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.sports_soccer_rounded,
                                        color: _sky,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              opponent.isEmpty ? 'Opponent' : opponent,
                                              style: const TextStyle(
                                                color: _ink,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Matchday ${_toInt(data['matchday'])}',
                                              style: TextStyle(color: _inkSoft),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '$scoreA - $scoreB',
                                            style: const TextStyle(
                                              color: _ink,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          _statusChip(status),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}