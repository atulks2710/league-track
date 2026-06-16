import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class KnockoutTeamDetailsPage extends StatefulWidget {
  final String tournamentId;
  final String teamName;

  const KnockoutTeamDetailsPage({
    super.key,
    required this.tournamentId,
    required this.teamName,
  });

  @override
  State<KnockoutTeamDetailsPage> createState() => _KnockoutTeamDetailsPageState();
}

class _KnockoutTeamDetailsPageState extends State<KnockoutTeamDetailsPage> {
  static const Color _bg1 = Color(0xFFEAF8FF);
  static const Color _bg2 = Color(0xFFDDEBFF);
  static const Color _bg3 = Color(0xFFE9DDFF);

  static const Color _sky = Color(0xFF38BDF8);
  static const Color _lavender = Color(0xFFC4B5FD);
  static const Color _lavenderSoft = Color(0xFFE9D5FF);

  static const Color _ink = Color(0xFF1F3B57);
  static const Color _inkSoft = Color(0xFF55708A);

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _normalizeStatus(dynamic value) =>
      (value ?? '').toString().trim().toLowerCase();

  String _roundLabelFromSize(int size) {
    switch (size) {
      case 64:
        return 'Round of 64';
      case 32:
        return 'Round of 32';
      case 16:
        return 'Round of 16';
      case 8:
        return 'Quarter Final';
      case 4:
        return 'Semi Final';
      case 2:
        return 'Final';
      default:
        return 'Round of $size';
    }
  }

  String _roundLabelForIndex(int initialBracketSize, int roundIndex) {
    var size = initialBracketSize;
    for (var i = 1; i < roundIndex; i++) {
      size = size ~/ 2;
      if (size < 2) break;
    }
    if (size < 2) size = 2;
    return _roundLabelFromSize(size);
  }

  int _nextPowerOfTwo(int value) {
    if (value <= 1) return 1;
    var power = 1;
    while (power < value) {
      power <<= 1;
    }
    return power;
  }

  bool _isCompletedMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'completed' || status == 'finished' || status == 'bye';
  }

  String _displayScore(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '0' : text;
  }

  String? _determineWinnerTeam({
    required String homeTeam,
    required String awayTeam,
    required int homeScore,
    required int awayScore,
    required int penaltyHome,
    required int penaltyAway,
  }) {
    if (homeScore != awayScore) {
      return homeScore > awayScore ? homeTeam : awayTeam;
    }
    if (penaltyHome != penaltyAway) {
      return penaltyHome > penaltyAway ? homeTeam : awayTeam;
    }
    return null;
  }

  Color _statusBg(String raw) {
    final v = raw.trim().toLowerCase();
    if (v == 'live' || v == 'ongoing') return _sky.withOpacity(0.16);
    if (v == 'completed' || v == 'finished') {
      return const Color(0xFF22C55E).withOpacity(0.16);
    }
    if (v == 'pending_verification' || v == 'pending') {
      return const Color(0xFFFBBF24).withOpacity(0.18);
    }
    if (v == 'disputed') return const Color(0xFFF87171).withOpacity(0.16);
    if (v == 'bye') return _lavender.withOpacity(0.18);
    return _lavender.withOpacity(0.16);
  }

  Color _statusFg(String raw) {
    final v = raw.trim().toLowerCase();
    if (v == 'live' || v == 'ongoing') return const Color(0xFF0EA5E9);
    if (v == 'completed' || v == 'finished') return const Color(0xFF16A34A);
    if (v == 'pending_verification' || v == 'pending') {
      return const Color(0xFFB45309);
    }
    if (v == 'disputed') return const Color(0xFFDC2626);
    if (v == 'bye') return const Color(0xFF7C3AED);
    return const Color(0xFF7C3AED);
  }

  String _statusLabel(String raw) {
    final v = raw.trim().toLowerCase();
    if (v == 'live' || v == 'ongoing') return 'Live 🔴';
    if (v == 'completed' || v == 'finished') return 'Completed ✅';
    if (v == 'pending_verification' || v == 'pending') return 'Pending ⏳';
    if (v == 'disputed') return 'Disputed ⚠️';
    if (v == 'bye') return 'Bye';
    return 'Upcoming';
  }

  Widget _chip(String text, Color bgColor, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: bgColor.withOpacity(0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _summaryCard(String title, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _sky.withOpacity(0.14)),
          boxShadow: [
            BoxShadow(
              color: _sky.withOpacity(0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, color: _sky),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: _inkSoft, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _matchRowCard({
    required String roundLabel,
    required String homeTeam,
    required String awayTeam,
    required String status,
    required int homeScore,
    required int awayScore,
    required int penaltyHome,
    required int penaltyAway,
    required bool isHomeWinner,
    required bool isAwayWinner,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _sky.withOpacity(0.14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _chip(roundLabel, const Color(0xFFE0F2FE), _ink),
              const Spacer(),
              _chip(_statusLabel(status), _statusBg(status), _statusFg(status)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  homeTeam,
                  style: TextStyle(
                    color: isHomeWinner ? const Color(0xFF16A34A) : _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '$homeScore',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  awayTeam,
                  style: TextStyle(
                    color: isAwayWinner ? const Color(0xFF16A34A) : _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '$awayScore',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          if (penaltyHome != 0 || penaltyAway != 0) ...[
            const SizedBox(height: 8),
            Text(
              'Penalties: $penaltyHome - $penaltyAway',
              style: TextStyle(
                color: _inkSoft,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg1,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          widget.teamName,
          style: const TextStyle(
            color: _ink,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _ink),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_bg1, _bg2, _bg3],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('online_tournaments')
              .doc(widget.tournamentId)
              .snapshots(),
          builder: (context, tournamentSnapshot) {
            if (tournamentSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: _sky),
              );
            }

            if (!tournamentSnapshot.hasData || !tournamentSnapshot.data!.exists) {
              return Center(
                child: Text(
                  'Tournament not found',
                  style: TextStyle(color: _inkSoft),
                ),
              );
            }

            final tournamentData = tournamentSnapshot.data!.data() ?? {};
            final participantsRef = FirebaseFirestore.instance
                .collection('online_tournaments')
                .doc(widget.tournamentId)
                .collection('participants');
            final matchesRef = FirebaseFirestore.instance
                .collection('online_tournaments')
                .doc(widget.tournamentId)
                .collection('matches');

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: participantsRef.snapshots(),
              builder: (context, participantsSnapshot) {
                final participants = participantsSnapshot.data?.docs ?? [];
                final initialBracketSize =
                    _toInt(tournamentData['knockoutBracketSize']) <= 0
                        ? _nextPowerOfTwo(participants.length)
                        : _toInt(tournamentData['knockoutBracketSize']);

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: matchesRef.snapshots(),
                  builder: (context, matchesSnapshot) {
                    if (matchesSnapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(color: _sky),
                      );
                    }

                    final matches = matchesSnapshot.data?.docs ?? [];

                    final teamMatches = matches.where((doc) {
                      final data = doc.data();
                      final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '')
                          .toString()
                          .trim();
                      final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '')
                          .toString()
                          .trim();
                      return homeTeam == widget.teamName || awayTeam == widget.teamName;
                    }).toList()
                      ..sort((a, b) {
                        final aRound = _toInt(a.data()['roundIndex']);
                        final bRound = _toInt(b.data()['roundIndex']);
                        if (aRound != bRound) return aRound.compareTo(bRound);
                        final aOrder = _toInt(a.data()['matchOrder']);
                        final bOrder = _toInt(b.data()['matchOrder']);
                        if (aOrder != bOrder) return aOrder.compareTo(bOrder);
                        return a.id.compareTo(b.id);
                      });

                    final wins = <String>{};
                    final losses = <String>{};
                    int goalsFor = 0;
                    int goalsAgainst = 0;
                    int penaltiesWon = 0;

                    for (final doc in teamMatches) {
                      final data = doc.data();
                      final homeTeam =
                          (data['homeTeam'] ?? data['teamA'] ?? '').toString();
                      final awayTeam =
                          (data['awayTeam'] ?? data['teamB'] ?? '').toString();
                      final homeScore = _toInt(data['scoreA']);
                      final awayScore = _toInt(data['scoreB']);
                      final penHome = _toInt(data['penaltyA'] ?? data['penaltyHome']);
                      final penAway = _toInt(data['penaltyB'] ?? data['penaltyAway']);

                      if (widget.teamName == homeTeam) {
                        goalsFor += homeScore;
                        goalsAgainst += awayScore;
                        final winner = _determineWinnerTeam(
                          homeTeam: homeTeam,
                          awayTeam: awayTeam,
                          homeScore: homeScore,
                          awayScore: awayScore,
                          penaltyHome: penHome,
                          penaltyAway: penAway,
                        );
                        if (winner == widget.teamName) {
                          wins.add(doc.id);
                          if (homeScore == awayScore && penHome > penAway) {
                            penaltiesWon++;
                          }
                        } else if (winner == awayTeam) {
                          losses.add(doc.id);
                        }
                      } else if (widget.teamName == awayTeam) {
                        goalsFor += awayScore;
                        goalsAgainst += homeScore;
                        final winner = _determineWinnerTeam(
                          homeTeam: homeTeam,
                          awayTeam: awayTeam,
                          homeScore: homeScore,
                          awayScore: awayScore,
                          penaltyHome: penHome,
                          penaltyAway: penAway,
                        );
                        if (winner == widget.teamName) {
                          wins.add(doc.id);
                          if (homeScore == awayScore && penAway > penHome) {
                            penaltiesWon++;
                          }
                        } else if (winner == homeTeam) {
                          losses.add(doc.id);
                        }
                      }
                    }

                    final completed = teamMatches.where((m) => _isCompletedMatch(m.data())).length;

                    final currentRoundIndex = teamMatches.isEmpty
                        ? 1
                        : teamMatches
                            .map((m) => _toInt(m.data()['roundIndex']))
                            .reduce((a, b) => a > b ? a : b);

                    return CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFE0F2FE), Color(0xFFE9D5FF)],
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                ),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: _sky.withOpacity(0.18)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Knockout Journey',
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    widget.teamName,
                                    style: const TextStyle(
                                      color: Color(0xFF17324B),
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Matches, goals, penalties and round progression only',
                                    style: TextStyle(
                                      color: _inkSoft,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                _summaryCard('Matches', '$completed', Icons.sports_soccer_rounded),
                                const SizedBox(width: 10),
                                _summaryCard('Wins', '${wins.length}', Icons.emoji_events_rounded),
                              ],
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                _summaryCard('Goals For', '$goalsFor', Icons.add_circle_outline_rounded),
                                const SizedBox(width: 10),
                                _summaryCard('Goals Against', '$goalsAgainst', Icons.remove_circle_outline_rounded),
                              ],
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                _summaryCard('Penalty Wins', '$penaltiesWon', Icons.local_fire_department_rounded),
                                const SizedBox(width: 10),
                                _summaryCard('Current Round', _roundLabelForIndex(initialBracketSize, currentRoundIndex), Icons.timeline_rounded),
                              ],
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 16)),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'Matches',
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 12)),
                        if (teamMatches.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: Text(
                                'No matches found for this team',
                                style: TextStyle(
                                  color: _inkSoft,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final doc = teamMatches[index];
                                  final data = doc.data();
                                  final homeTeam =
                                      (data['homeTeam'] ?? data['teamA'] ?? '-').toString();
                                  final awayTeam =
                                      (data['awayTeam'] ?? data['teamB'] ?? '-').toString();
                                  final homeScore = _toInt(data['scoreA']);
                                  final awayScore = _toInt(data['scoreB']);
                                  final penHome = _toInt(data['penaltyA'] ?? data['penaltyHome']);
                                  final penAway = _toInt(data['penaltyB'] ?? data['penaltyAway']);
                                  final status = (data['status'] ?? 'upcoming').toString();
                                  final roundIndex = _toInt(data['roundIndex']);
                                  final roundLabel = _roundLabelForIndex(initialBracketSize, roundIndex);

                                  final winnerTeam = (data['winnerTeam'] ?? '').toString();
                                  final isHomeWinner = winnerTeam.isNotEmpty && winnerTeam == homeTeam;
                                  final isAwayWinner = winnerTeam.isNotEmpty && winnerTeam == awayTeam;

                                  return _matchRowCard(
                                    roundLabel: roundLabel,
                                    homeTeam: homeTeam,
                                    awayTeam: awayTeam,
                                    status: status,
                                    homeScore: homeScore,
                                    awayScore: awayScore,
                                    penaltyHome: penHome,
                                    penaltyAway: penAway,
                                    isHomeWinner: isHomeWinner,
                                    isAwayWinner: isAwayWinner,
                                  );
                                },
                                childCount: teamMatches.length,
                              ),
                            ),
                          ),
                      ],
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
