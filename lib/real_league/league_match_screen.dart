import 'dart:math';

import 'package:appdemo/real_league/league_match_detail.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

class LeagueMatchScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> tournamentData;

  const LeagueMatchScreen({
    super.key,
    required this.docId,
    required this.tournamentData,
  });

  @override
  State<LeagueMatchScreen> createState() => _LeagueMatchScreenState();
}

class _LeagueMatchScreenState extends State<LeagueMatchScreen>
    with SingleTickerProviderStateMixin {
  bool isHost = false;
  late final AnimationController _pulseController;
  final CollectionReference<Map<String, dynamic>> _tournamentsColl =
      FirebaseFirestore.instance.collection('tournaments');

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);

  @override
  void initState() {
    super.initState();
    _determineHost();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _determineHost() {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid ?? '';
    final creatorId = widget.tournamentData['creatorId'] as String? ?? '';
    isHost = uid.isNotEmpty && uid == creatorId;
    if (mounted) setState(() {});
  }

  List<_FixtureItem> _parseFixtures(List<QueryDocumentSnapshot> docs) {
    final items = <_FixtureItem>[];
    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      items.add(_FixtureItem.fromMap(doc.id, data));
    }
    items.sort((a, b) {
      final pa = a.statusPriority;
      final pb = b.statusPriority;
      if (pa != pb) return pa.compareTo(pb);
      if (a.roundNumber != b.roundNumber) return a.roundNumber.compareTo(b.roundNumber);
      return a.createdAtMs.compareTo(b.createdAtMs);
    });
    return items;
  }

  List<_FixtureItem> _sortByRound(List<_FixtureItem> items) {
    final copy = [...items];
    copy.sort((a, b) {
      if (a.roundNumber != b.roundNumber) return a.roundNumber.compareTo(b.roundNumber);
      if (a.statusPriority != b.statusPriority) return a.statusPriority.compareTo(b.statusPriority);
      return a.createdAtMs.compareTo(b.createdAtMs);
    });
    return copy;
  }

  Map<int, List<_FixtureItem>> _groupByRound(List<_FixtureItem> items) {
    final grouped = <int, List<_FixtureItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.roundNumber, () => []).add(item);
    }
    for (final entry in grouped.entries) {
      entry.value.sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
    }
    return Map.fromEntries(
      grouped.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  bool _hasFixtures(QuerySnapshot snap) => snap.docs.isNotEmpty;

  Future<void> _onSchedulePressed() async {
    final choice = await showDialog<_RoundRobinType>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Schedule Matches',
          style: GoogleFonts.montserrat(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Choose the league format to generate fixtures.',
          style: GoogleFonts.montserrat(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _RoundRobinType.single),
            child: const Text('Single Round-Robin'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, _RoundRobinType.doubleRound),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
            ),
            child: const Text('Double Round-Robin'),
          ),
        ],
      ),
    );

    if (choice == null) return;

    try {
      await _generateAndSaveFixtures(choice);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fixtures scheduled successfully (${choice == _RoundRobinType.single ? 'Single' : 'Double'} round-robin).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to schedule fixtures: $e')),
      );
    }
  }

  Future<void> _generateAndSaveFixtures(_RoundRobinType type) async {
    final joinedSnap = await _tournamentsColl
        .doc(widget.docId)
        .collection('joinedTeams')
        .get();

    final teams = joinedSnap.docs
        .map(
          (doc) => _TeamSeed(
            id: doc.id,
            name: doc['teamName'] as String? ?? 'Unknown Team',
          ),
        )
        .toList();

    if (teams.length < 2) {
      throw Exception('Need at least two teams to generate fixtures.');
    }

    final rounds = _createRoundRobin(teams, type);
    final batch = FirebaseFirestore.instance.batch();
    final fixturesRef = _tournamentsColl.doc(widget.docId).collection('fixtures');

    for (var roundIndex = 0; roundIndex < rounds.length; roundIndex++) {
      final fixtures = rounds[roundIndex];
      final roundNumber = roundIndex + 1;

      for (final fix in fixtures) {
        final doc = fixturesRef.doc();
        batch.set(doc, {
          'teamHome': fix.home.name,
          'teamHomeId': fix.home.id,
          'teamAway': fix.away.name,
          'teamAwayId': fix.away.id,
          'round': roundNumber,
          'scoreHome': 0,
          'scoreAway': 0,
          'matchStatus': 'notStarted',
          'pointsProcessed': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    }

    await batch.commit();
    await _tournamentsColl.doc(widget.docId).update({
      'fixturesGenerated': true,
      'fixturesCreatedAt': FieldValue.serverTimestamp(),
    });
  }

  List<List<_FixturePair>> _createRoundRobin(
    List<_TeamSeed> teams,
    _RoundRobinType type,
  ) {
    final list = List<_TeamSeed?>.from(teams);
    if (list.length.isOdd) list.add(null);

    final n = list.length;
    final rounds = <List<_FixturePair>>[];

    for (var round = 0; round < n - 1; round++) {
      final fixtures = <_FixturePair>[];
      for (var i = 0; i < n ~/ 2; i++) {
        final a = list[i];
        final b = list[n - 1 - i];
        if (a != null && b != null) {
          fixtures.add(_FixturePair(home: a, away: b));
        }
      }
      final last = list.removeLast();
      list.insert(1, last);
      rounds.add(fixtures);
    }

    if (type == _RoundRobinType.doubleRound) {
      final mirror = rounds
          .map(
            (round) => round
                .map((f) => _FixturePair(home: f.away, away: f.home))
                .toList(),
          )
          .toList();
      rounds.addAll(mirror);
    }

    return rounds;
  }

  int _roundPriority(List<_FixtureItem> items) {
    if (items.any((e) => e.isLive)) return 0;
    if (items.any((e) => e.isUpcoming)) return 1;
    if (items.any((e) => e.isFinished)) return 2;
    return 1;
  }

  String _sectionSubtitle(String kind) {
    switch (kind) {
      case 'live':
        return 'Current matches move to the top automatically.';
      case 'upcoming':
        return 'These fixtures are waiting to kick off.';
      case 'finished':
        return 'Finished matches stay at the bottom.';
      default:
        return '';
    }
  }

  Widget _buildHeader(QuerySnapshot snap, List<_FixtureItem> items) {
    final liveCount = items.where((e) => e.isLive).length;
    final upcomingCount = items.where((e) => e.isUpcoming).length;
    final finishedCount = items.where((e) => e.isFinished).length;
    final teamsCount = widget.tournamentData['teamsRequired']?.toString() ?? '-';
    final location = [
      (widget.tournamentData['district'] ?? '').toString(),
      (widget.tournamentData['state'] ?? '').toString(),
    ].where((e) => e.trim().isNotEmpty).join(', ');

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
              top: -35,
              right: -35,
              child: _GlowBlob(color: _accent.withOpacity(0.12), size: 120),
            ),
            Positioned(
              left: -35,
              bottom: -35,
              child: _GlowBlob(color: _gold.withOpacity(0.10), size: 120),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.maybePop(context),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withOpacity(0.08),
                            border: Border.all(color: Colors.white.withOpacity(0.10)),
                          ),
                          child: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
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
                        Icons.emoji_events_outlined,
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
                            'League Matches',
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
                            location.isEmpty ? 'League Tournament' : location,
                            maxLines: 1,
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
                    if (isHost && !_hasFixtures(snap))
                      _HeaderActionButton(
                        label: 'Schedule',
                        icon: Icons.schedule,
                        color: _gold,
                        onTap: _onSchedulePressed,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _HeaderPill(
                      icon: Icons.groups_rounded,
                      label: '$teamsCount Teams',
                      color: _accent,
                    ),
                    const SizedBox(width: 8),
                    _HeaderPill(
                      icon: Icons.circle,
                      label: '$liveCount Live',
                      color: _danger,
                    ),
                    const SizedBox(width: 8),
                    _HeaderPill(
                      icon: Icons.schedule,
                      label: '$upcomingCount Upcoming',
                      color: _gold,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Row(
                    children: [
                      AnimatedBuilder(
                        animation: _pulseController,
                        builder: (_, __) {
                          final t = _pulseController.value;
                          final scale = 0.92 + (sin(t * pi * 2).abs() * 0.12);
                          return Transform.scale(
                            scale: scale,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: liveCount > 0 ? _danger : _success,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (liveCount > 0 ? _danger : _success).withOpacity(0.28),
                                    blurRadius: 16,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          liveCount > 0
                              ? 'Live fixtures are shown first, then upcoming, then finished.'
                              : 'Upcoming fixtures appear first until live matches start.',
                          style: GoogleFonts.montserrat(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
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
    );
  }

  Widget _buildNoFixturesView() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [_gold.withOpacity(0.24), Colors.transparent],
              ),
            ),
            child: const Icon(Icons.event_busy, size: 40, color: Colors.white),
          ),
          const SizedBox(height: 18),
          Text(
            isHost
                ? 'No fixtures have been scheduled yet.\nTap schedule to generate the league fixtures.'
                : 'Fixtures will appear here once the host schedules them.',
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              fontSize: 16,
              height: 1.5,
              color: Colors.white.withOpacity(0.9),
              fontWeight: FontWeight.w500,
            ),
          ),
          if (isHost) ...[
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _onSchedulePressed,
              icon: const Icon(Icons.schedule),
              label: const Text('Schedule Matches'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLiveFixtureCard(_FixtureItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _MatchCard(
        data: item,
        highlightColor: _danger,
        onTap: () => _openFixture(item.id),
      ).animate().fadeIn(duration: 320.ms).slideY(
            begin: 0.08,
            end: 0,
            duration: 320.ms,
          ),
    );
  }

  Widget _buildUpcomingFixtureCard(_FixtureItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _UpcomingFixtureCard(
        data: item,
        accent: _gold,
        onTap: () => _openFixture(item.id),
      ).animate().fadeIn(duration: 320.ms).slideY(
            begin: 0.08,
            end: 0,
            duration: 320.ms,
          ),
    );
  }

  Widget _buildFinishedFixtureCard(_FixtureItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _MatchCard(
        data: item,
        highlightColor: _success,
        onTap: () => _openFixture(item.id),
      ).animate().fadeIn(duration: 320.ms).slideY(
            begin: 0.08,
            end: 0,
            duration: 320.ms,
          ),
    );
  }

  void _openFixture(String fixtureId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LeagueMatchDetailScreen(
          tournamentId: widget.docId,
          fixtureId: fixtureId,
          tournamentData: widget.tournamentData,
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, String subtitle, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _SectionTitle(
        title: title,
        subtitle: subtitle,
        accent: accent,
      ),
    );
  }

  Widget _liveSection(List<_FixtureItem> items) {
    if (items.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => _buildLiveFixtureCard(items[index]),
        childCount: items.length,
      ),
    );
  }

  Widget _upcomingSection(Map<int, List<_FixtureItem>> grouped) {
    final roundCards = grouped.entries.toList();
    if (roundCards.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final entry = roundCards[index];
          final roundItems = _sortByRound(entry.value);
          final total = roundItems.length;
          final upcomingCount = roundItems.where((e) => e.isUpcoming).length;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _RoundMatchSectionCard(
              roundNumber: entry.key,
              total: total,
              completed: roundItems.where((e) => e.isFinished).length,
              upcoming: upcomingCount,
              accent: _gold,
              children: roundItems.map(_buildUpcomingFixtureCard).toList(),
            ),
          );
        },
        childCount: roundCards.length,
      ),
    );
  }

  Widget _finishedSection(Map<int, List<_FixtureItem>> grouped) {
    final roundCards = grouped.entries.toList();
    if (roundCards.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final entry = roundCards[index];
          final roundItems = _sortByRound(entry.value);
          final total = roundItems.length;
          final finishedCount = roundItems.where((e) => e.isFinished).length;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _RoundMatchSectionCard(
              roundNumber: entry.key,
              total: total,
              completed: finishedCount,
              upcoming: roundItems.where((e) => e.isUpcoming).length,
              accent: _success,
              children: roundItems.map(_buildFinishedFixtureCard).toList(),
            ),
          );
        },
        childCount: roundCards.length,
      ),
    );
  }

  Widget _buildContent(QuerySnapshot snap) {
    final items = _parseFixtures(snap.docs);
    final live = items.where((e) => e.isLive).toList();
    final upcoming = items.where((e) => e.isUpcoming).toList();
    final finished = items.where((e) => e.isFinished).toList();

    final upcomingGrouped = _groupByRound(upcoming);
    final finishedGrouped = _groupByRound(finished);

    if (items.isEmpty) {
      return CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: _buildHeader(snap, items),
            ),
          ),
          SliverToBoxAdapter(
            child: _buildNoFixturesView(),
          ),
        ],
      );
    }

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: _buildHeader(snap, items).animate().fadeIn(duration: 420.ms).slideY(
                  begin: -0.06,
                  end: 0,
                  duration: 420.ms,
                  curve: Curves.easeOutCubic,
                ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _QuickStatRow(
              teamsLabel: '${widget.tournamentData['teamsRequired']?.toString() ?? '-'} Teams',
              fixturesLabel: '${items.length} Fixtures',
              liveLabel: '${live.length} Live',
              accent: _accent,
              gold: _gold,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        if (live.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _sectionHeader(
              'Live Fixtures',
              _sectionSubtitle('live'),
              _danger,
            ),
          ),
          _liveSection(live),
        ],
        if (upcoming.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _sectionHeader(
              'Upcoming Fixtures',
              _sectionSubtitle('upcoming'),
              _gold,
            ),
          ),
          _upcomingSection(upcomingGrouped),
        ],
        if (finished.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _sectionHeader(
              'Finished Fixtures',
              _sectionSubtitle('finished'),
              _success,
            ),
          ),
          _finishedSection(finishedGrouped),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 90)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: _tournamentsColl.doc(widget.docId).collection('fixtures').snapshots(),
      builder: (ctx, snap) {
        if (snap.hasError) {
          return Scaffold(
            backgroundColor: _bg,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Error loading fixtures: ${snap.error}',
                  style: GoogleFonts.montserrat(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        if (!snap.hasData) {
          return const Scaffold(
            backgroundColor: _bg,
            body: Center(child: CircularProgressIndicator()),
          );
        }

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
                          colors: [Color(0xFF0B1120), Color(0xFF111B3A)],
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
                child: _GlowBlob(color: _accent.withOpacity(0.14), size: 180),
              ),
              Positioned(
                top: 120,
                left: -50,
                child: _GlowBlob(color: _gold.withOpacity(0.12), size: 140),
              ),
              SafeArea(child: _buildContent(snap.data!)),
            ],
          ),
          floatingActionButton: isHost && !_hasFixtures(snap.data!)
              ? FloatingActionButton.extended(
                  backgroundColor: _gold,
                  foregroundColor: Colors.black,
                  onPressed: _onSchedulePressed,
                  icon: const Icon(Icons.schedule),
                  label: const Text('Schedule'),
                )
              : null,
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;

  const _SectionTitle({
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
              width: 5,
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

class _HeaderActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _HeaderActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withOpacity(0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _HeaderPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickStatRow extends StatelessWidget {
  final String teamsLabel;
  final String fixturesLabel;
  final String liveLabel;
  final Color accent;
  final Color gold;
static const _danger = Color(0xFFE74C3C);
  const _QuickStatRow({
    required this.teamsLabel,
    required this.fixturesLabel,
    required this.liveLabel,
    required this.accent,
    required this.gold,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MiniChip(
            label: teamsLabel,
            icon: Icons.groups_rounded,
            color: accent,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MiniChip(
            label: fixturesLabel,
            icon: Icons.event_note_outlined,
            color: gold,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MiniChip(
            label: liveLabel,
            icon: Icons.circle,
            color: _danger,
          ),
        ),
      ],
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _MiniChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowBlob({
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color,
            blurRadius: 80,
            spreadRadius: 28,
          ),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final _FixtureItem data;
  final Color highlightColor;
  final VoidCallback onTap;
static const _danger = Color(0xFFE74C3C);

static const _violet = Color(0xFF9B59B6);
static const _card = Color(0xFF1B2631);
static const _card2 = Color(0xFF212F45);
static const _success = Color(0xFF2ECC71);
  const _MatchCard({
    required this.data,
    required this.highlightColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                _card.withOpacity(0.96),
                _card2.withOpacity(0.96),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: highlightColor.withOpacity(0.26),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.28),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _StatusChip(
                      text: data.statusText,
                      color: data.statusColor,
                      pulse: data.isLive,
                    ),
                    const SizedBox(width: 8),
                    _StatusChip(
                      text: 'MATCHDAY ${data.roundNumber}',
                      color: _violet,
                    ),
                    const Spacer(),
                    if (data.isLive) const _StatusChip(text: 'LIVE', color: _danger),
                    if (data.isFinished) const SizedBox(width: 8),
                    if (data.isFinished) const _StatusChip(text: 'FT', color: _success),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.home,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.bebasNeue(
                              fontSize: 24,
                              height: 0.95,
                              color: Colors.white,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            data.isUpcoming ? '—' : '${data.homeScore}',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 28,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: highlightColor.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: highlightColor.withOpacity(0.25)),
                            ),
                            child: Text(
                              data.isUpcoming ? 'VS' : data.statusText,
                              style: GoogleFonts.montserrat(
                                color: highlightColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            data.isUpcoming ? '—' : '${data.awayScore}',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 28,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            data.away,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: GoogleFonts.bebasNeue(
                              fontSize: 24,
                              height: 0.95,
                              color: Colors.white,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            data.isUpcoming ? '—' : '${data.awayScore}',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 28,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (data.isLive) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(Icons.circle, size: 10, color: _danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Live now',
                          style: GoogleFonts.montserrat(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (data.isFinished && data.homeScore == data.awayScore) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Drawn fixture',
                    style: GoogleFonts.montserrat(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpcomingFixtureCard extends StatelessWidget {
  final _FixtureItem data;
  final Color accent;
  final VoidCallback onTap;

  const _UpcomingFixtureCard({
    required this.data,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: Colors.white.withOpacity(0.05),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.home,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 24,
                        height: 0.95,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '—',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 24,
                        color: Colors.white.withOpacity(0.45),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: accent.withOpacity(0.22)),
                      ),
                      child: Text(
                        'Upcoming',
                        style: GoogleFonts.montserrat(
                          color: accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'VS',
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      data.away,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 24,
                        height: 0.95,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '—',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 24,
                        color: Colors.white.withOpacity(0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundMatchSectionCard extends StatelessWidget {
  final int roundNumber;
  final int total;
  final int completed;
  final int upcoming;
  final Color accent;
  final List<Widget> children;
static const _card2 = Color(0xFF212F45);
  const _RoundMatchSectionCard({
    required this.roundNumber,
    required this.total,
    required this.completed,
    required this.upcoming,
    required this.accent,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            _card2.withOpacity(0.95),
            const Color(0xFF0F172A).withOpacity(0.95),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.22),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Matchday $roundNumber',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 30,
                      height: 0.95,
                      color: Colors.white,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withOpacity(0.22)),
                  ),
                  child: Text(
                    upcoming > 0 ? 'Upcoming' : 'Finished',
                    style: GoogleFonts.montserrat(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '$completed/$total finished',
              style: GoogleFonts.montserrat(
                fontSize: 12.5,
                color: Colors.white.withOpacity(0.7),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String text;
  final Color color;
  final bool pulse;

  const _StatusChip({
    required this.text,
    required this.color,
    this.pulse = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Text(
        text,
        style: GoogleFonts.montserrat(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: 1.0,
        ),
      ),
    );

    if (!pulse) return content;
    return AnimatedOpacity(
      opacity: 0.9,
      duration: const Duration(milliseconds: 600),
      child: content,
    );
  }
}

class _FixtureItem {
  final String id;
  final String home;
  final String away;
  final int homeScore;
  final int awayScore;
  final String status;
  final int roundNumber;
  final int createdAtMs;

  const _FixtureItem({
    required this.id,
    required this.home,
    required this.away,
    required this.homeScore,
    required this.awayScore,
    required this.status,
    required this.roundNumber,
    required this.createdAtMs,
  });

  factory _FixtureItem.fromMap(String id, Map<String, dynamic> data) {
    final status = data['matchStatus'] as String? ?? 'notStarted';
    final roundNumber = (data['round'] is num)
        ? (data['round'] as num).toInt()
        : int.tryParse('${data['round']}') ?? 0;
    final createdAt = data['createdAt'] as Timestamp?;
    return _FixtureItem(
      id: id,
      home: data['teamHome'] as String? ?? '',
      away: data['teamAway'] as String? ?? '',
      homeScore: (data['scoreHome'] is num)
          ? (data['scoreHome'] as num).toInt()
          : int.tryParse('${data['scoreHome']}') ?? 0,
      awayScore: (data['scoreAway'] is num)
          ? (data['scoreAway'] as num).toInt()
          : int.tryParse('${data['scoreAway']}') ?? 0,
      status: status,
      roundNumber: roundNumber,
      createdAtMs: createdAt?.millisecondsSinceEpoch ?? 0,
    );
  }

  bool get isLive => status == 'firstHalf' || status == 'secondHalf' || status == 'halfTime';
  bool get isUpcoming => status == 'notStarted';
  bool get isFinished => status == 'fullTime';

  int get statusPriority {
    if (isLive) return 0;
    if (isUpcoming) return 1;
    if (isFinished) return 2;
    return 1;
  }

  String get statusText {
    switch (status) {
      case 'firstHalf':
        return '1st Half';
      case 'secondHalf':
        return '2nd Half';
      case 'halfTime':
        return 'Half Time';
      case 'fullTime':
        return 'Full Time';
      case 'notStarted':
      default:
        return 'Upcoming';
    }
  }
static const Color _danger = Color(0xFFE57373);
static const Color _success = Color(0xFF81C784);
static const Color _gold = Color(0xFFFFD54F);

  Color get statusColor {
    switch (status) {
      case 'firstHalf':
      case 'secondHalf':
        return _danger ;
      case 'halfTime':
        return _gold;
      case 'fullTime':
        return _success;
      case 'notStarted':
      default:
        return const Color(0xFF8A94B8);
    }
  }
}

class _TeamSeed {
  final String id;
  final String name;

  _TeamSeed({
    required this.id,
    required this.name,
  });
}

class _FixturePair {
  final _TeamSeed home;
  final _TeamSeed away;

  _FixturePair({
    required this.home,
    required this.away,
  });
}

enum _RoundRobinType { single, doubleRound }
