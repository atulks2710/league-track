import 'dart:async';
import 'dart:math' as math;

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
  final CollectionReference<Map<String, dynamic>> _tournamentsColl =
      FirebaseFirestore.instance.collection('tournaments');

  late final AnimationController _pulseController;
  late final ValueNotifier<int> _tick;
  Timer? _timer;
  bool isHost = false;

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
    _tick = ValueNotifier<int>(0);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
    _determineHost();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _tick.value++;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tick.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _determineHost() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final creatorId = (widget.tournamentData['creatorId'] ??
            widget.tournamentData['createdBy'] ??
            widget.tournamentData['hostId'] ??
            widget.tournamentData['ownerId'] ??
            '')
        .toString();
    isHost = uid.isNotEmpty && uid == creatorId;
    if (mounted) setState(() {});
  }

  int _toInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) {
      final i = int.tryParse(v);
      if (i != null) return i;
      final d = double.tryParse(v);
      if (d != null) return d.toInt();
    }
    return 0;
  }

  bool _hasFixtures(QuerySnapshot<Map<String, dynamic>> snap) => snap.docs.isNotEmpty;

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
            name: (doc.data()['teamName'] as String? ?? 'Unknown Team').trim(),
          ),
        )
        .where((t) => t.name.isNotEmpty)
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
          'halfState': 'notStarted',
          'phaseStart': null,
          'elapsedSeconds': 0,
          'firstHalfMin': 45,
          'secondHalfMin': 45,
          'extraFirstMin': 0,
          'extraSecondMin': 0,
          'penaltyA': null,
          'penaltyB': null,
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

  List<_FixturePair> _mirrorRound(List<_FixturePair> round) {
    return round.map((f) => _FixturePair(home: f.away, away: f.home)).toList();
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
      rounds.addAll(rounds.map(_mirrorRound).toList());
    }

    return rounds;
  }

  List<_FixtureItem> _parseFixtures(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final items = <_FixtureItem>[];
    for (final doc in docs) {
      items.add(_FixtureItem.fromMap(doc.id, doc.data()));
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
    final copy = List<_FixtureItem>.from(items);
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
      final round = item.roundNumber <= 0 ? 1 : item.roundNumber;
      grouped.putIfAbsent(round, () => []);
      grouped[round]!.add(item);
    }
    final sortedKeys = grouped.keys.toList()..sort();
    return {
      for (final key in sortedKeys)
        key: _sortByRound(grouped[key] ?? const <_FixtureItem>[]),
    };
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

  Widget _buildHeader(List<_FixtureItem> items) {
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
      child: Column(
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
              if (isHost && items.isEmpty)
                _HeaderActionButton(
                  label: 'Schedule',
                  icon: Icons.schedule,
                  color: _gold,
                  onTap: _onSchedulePressed,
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
                    final scale = 0.92 + (math.sin(_pulseController.value * math.pi * 2).abs() * 0.12);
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
                if (finishedCount > 0) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _success.withOpacity(0.22)),
                    ),
                    child: Text(
                      '$finishedCount FT',
                      style: GoogleFonts.montserrat(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoFixturesView() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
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
      ? 'No fixtures have been scheduled yet.\n'
        'Tap schedule to generate the league fixtures.'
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

  Widget _sectionTitle(String title, String subtitle, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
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
      ),
    );
  }

  Widget _liveFixtureCard(_FixtureItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _FixtureCard(
        data: item,
        highlightColor: _danger,
        tick: _tick,
        onTap: () => _openFixture(item.id),
      ).animate().fadeIn(duration: 320.ms).slideY(
            begin: 0.08,
            end: 0,
            duration: 320.ms,
          ),
    );
  }

  Widget _upcomingFixtureCard(_FixtureItem item) {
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

  Widget _finishedFixtureCard(_FixtureItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _FixtureCard(
        data: item,
        highlightColor: _success,
        tick: _tick,
        onTap: () => _openFixture(item.id),
      ).animate().fadeIn(duration: 320.ms).slideY(
            begin: 0.08,
            end: 0,
            duration: 320.ms,
          ),
    );
  }

  Widget _liveSection(List<_FixtureItem> items) {
    if (items.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => _liveFixtureCard(items[index]),
        childCount: items.length,
      ),
    );
  }

  Widget _roundSection(
    Map<int, List<_FixtureItem>> grouped, {
    required bool finished,
    required Color accent,
  }) {
    final roundCards = grouped.entries.toList();
    if (roundCards.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final entry = roundCards[index];
          final roundItems = _sortByRound(entry.value);
          final total = roundItems.length;
          final completed = roundItems.where((e) => finished ? e.isFinished : e.isLive).length;
          final upcomingCount = roundItems.where((e) => e.isUpcoming).length;

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _RoundMatchSectionCard(
              roundNumber: entry.key,
              total: total,
              completed: completed,
              upcoming: upcomingCount,
              accent: accent,
              finished: finished,
              children: roundItems
                  .map(finished ? _finishedFixtureCard : _upcomingFixtureCard)
                  .toList(),
            ),
          );
        },
        childCount: roundCards.length,
      ),
    );
  }

  Widget _buildContent(QuerySnapshot<Map<String, dynamic>> snap) {
    final items = _parseFixtures(snap.docs);
    final live = items.where((e) => e.isLive).toList();
    final upcoming = items.where((e) => e.isUpcoming).toList();
    final finished = items.where((e) => e.isFinished).toList();

    final upcomingGrouped = _groupByRound(upcoming);
    final finishedGrouped = _groupByRound(finished);

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: _buildHeader(items).animate().fadeIn(duration: 420.ms).slideY(
                  begin: -0.06,
                  end: 0,
                  duration: 420.ms,
                  curve: Curves.easeOutCubic,
                ),
          ),
        ),
        if (items.isEmpty)
          SliverToBoxAdapter(child: _buildNoFixturesView())
        else ...[
          if (live.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionTitle(
                'Live Fixtures',
                'Current matches are shown here first.',
                _danger,
              ),
            ),
            _liveSection(live),
          ],
          if (upcoming.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionTitle(
                'Upcoming Fixtures',
                'Waiting to kick off.',
                _gold,
              ),
            ),
            _roundSection(upcomingGrouped, finished: false, accent: _gold),
          ],
          if (finished.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionTitle(
                'Finished Fixtures',
                'Completed fixtures stay visible here.',
                _success,
              ),
            ),
            _roundSection(finishedGrouped, finished: true, accent: _success),
          ],
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }

  Widget _buildBody(QuerySnapshot<Map<String, dynamic>> snap) {
    return Stack(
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
        SafeArea(child: _buildContent(snap)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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
          body: _buildBody(snap.data!),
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

class _FixtureCard extends StatelessWidget {
  final _FixtureItem data;
  final Color highlightColor;
  final ValueNotifier<int> tick;
  final VoidCallback onTap;

  const _FixtureCard({
    required this.data,
    required this.highlightColor,
    required this.tick,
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
                const Color(0xFF1B2631).withOpacity(0.96),
                const Color(0xFF212F45).withOpacity(0.96),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: highlightColor.withOpacity(0.26)),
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
                      text: data.roundLabel,
                      color: _FixtureCardColors.violet,
                    ),
                    const Spacer(),
                    if (data.isLive) const _StatusChip(text: 'LIVE', color: _FixtureCardColors.danger),
                    if (data.isFinished) ...[
                      const SizedBox(width: 8),
                      const _StatusChip(text: 'FT', color: _FixtureCardColors.success),
                    ],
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
                              data.isUpcoming ? 'VS' : data.timerLabel(),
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
                  ValueListenableBuilder<int>(
                    valueListenable: tick,
                    builder: (_, __, ___) {
                      return Row(
                        children: [
                          const Icon(Icons.circle, size: 10, color: _FixtureCardColors.danger),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Live now • ${data.timerLabel()}',
                              style: GoogleFonts.montserrat(
                                color: Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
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
  final bool finished;
  final List<Widget> children;

  const _RoundMatchSectionCard({
    required this.roundNumber,
    required this.total,
    required this.completed,
    required this.upcoming,
    required this.accent,
    required this.finished,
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
            const Color(0xFF212F45).withOpacity(0.95),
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
                    finished ? 'Finished' : upcoming > 0 ? 'Upcoming' : 'Live',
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
              '$completed/$total shown',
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

class _FixtureCardColors {
  static const Color danger = Color(0xFFFF1744);
  static const Color success = Color(0xFF00E676);
  static const Color gold = Color(0xFFFFD54F);
  static const Color violet = Color(0xFF7C4DFF);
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
  final int elapsedSeconds;
  final int firstHalfMin;
  final int secondHalfMin;
  final int extraFirstMin;
  final int extraSecondMin;
  final int? phaseStartMs;
  final bool ended;

  const _FixtureItem({
    required this.id,
    required this.home,
    required this.away,
    required this.homeScore,
    required this.awayScore,
    required this.status,
    required this.roundNumber,
    required this.createdAtMs,
    required this.elapsedSeconds,
    required this.firstHalfMin,
    required this.secondHalfMin,
    required this.extraFirstMin,
    required this.extraSecondMin,
    required this.phaseStartMs,
    required this.ended,
  });

  factory _FixtureItem.fromMap(String id, Map<String, dynamic> data) {
    final rawStatus = (data['matchStatus'] ?? data['halfState'] ?? 'notStarted')
        .toString()
        .trim()
        .toLowerCase();
    final roundNumber = (data['round'] is num)
        ? (data['round'] as num).toInt()
        : int.tryParse('${data['round']}') ?? 0;
    final createdAt = data['createdAt'] as Timestamp?;
    final phaseStart = data['phaseStart'] as Timestamp?;

    return _FixtureItem(
      id: id,
      home: (data['teamHome'] ?? data['teamA'] ?? data['homeTeam'] ?? '').toString().trim(),
      away: (data['teamAway'] ?? data['teamB'] ?? data['awayTeam'] ?? '').toString().trim(),
      homeScore: _readInt(data, const ['scoreHome', 'scoreA', 'homeScore']),
      awayScore: _readInt(data, const ['scoreAway', 'scoreB', 'awayScore']),
      status: rawStatus.isEmpty ? 'notstarted' : rawStatus,
      roundNumber: roundNumber,
      createdAtMs: createdAt?.millisecondsSinceEpoch ?? 0,
      elapsedSeconds: _readInt(data, const ['elapsedSeconds', 'elapsed']),
      firstHalfMin: _fallback45(_readInt(data, const ['firstHalfMin', 'firstHalfDuration'])),
      secondHalfMin: _fallback45(_readInt(data, const ['secondHalfMin', 'secondHalfDuration'])),
      extraFirstMin: _readInt(data, const ['extraFirstMin']),
      extraSecondMin: _readInt(data, const ['extraSecondMin']),
      phaseStartMs: phaseStart?.millisecondsSinceEpoch,
      ended: data['isEnded'] as bool? ?? data['ended'] as bool? ?? false,
    );
  }

  static int _readInt(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final v = data[key];
      if (v == null) continue;
      if (v is int) return v;
      if (v is num) return v.toInt();
      final parsed = int.tryParse(v.toString());
      if (parsed != null) return parsed;
    }
    return 0;
  }

  static int _fallback45(int value) => value == 0 ? 45 : value;

  bool get isLive {
    final s = status;
    return s.contains('running') ||
        s == 'firsthalf' ||
        s == 'secondhalf' ||
        s == 'halftime' ||
        s == 'live' ||
        s == 'extra1running' ||
        s == 'extra2running';
  }

  bool get isUpcoming {
    final s = status;
    return s == 'notstarted' || s == 'upcoming' || s == 'scheduled';
  }

  bool get isFinished {
    final s = status;
    return ended ||
        s == 'fulltime' ||
        s == 'finished' ||
        s == 'ended' ||
        s == 'penaltiesdone' ||
        s == 'seconddone' ||
        s == 'firstdone' ||
        s == 'extra1done' ||
        s == 'extra2done' ||
        s.contains('done');
  }

  int get statusPriority {
    if (isLive) return 0;
    if (isUpcoming) return 1;
    if (isFinished) return 2;
    return 1;
  }

  String get statusText {
    switch (status) {
      case 'firsthalf':
        return '1st Half';
      case 'secondhalf':
        return '2nd Half';
      case 'halftime':
        return 'Half Time';
      case 'extra1running':
        return 'ET 1';
      case 'extra1done':
        return 'ET Break';
      case 'extra2running':
        return 'ET 2';
      case 'extra2done':
        return 'ET Done';
      case 'fulltime':
      case 'finished':
      case 'ended':
        return 'Full Time';
      case 'penaltiesdone':
        return 'PEN';
      case 'notstarted':
      case 'upcoming':
      default:
        return 'Upcoming';
    }
  }

  String get roundLabel {
    if (roundNumber > 0) return 'MATCHDAY $roundNumber';
    return 'MATCH';
  }

  String _formatMMSS(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  int _currentElapsedSeconds() {
    if (phaseStartMs == null) return elapsedSeconds;
    if (!isLive) return elapsedSeconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    final diff = ((now - phaseStartMs!) / 1000).floor();
    return math.max(0, elapsedSeconds + diff);
  }

  String timerLabel() {
    if (isUpcoming) return 'VS';
    if (isFinished) return 'FT';
    if (status == 'halftime' || status == 'extra1done') return 'HT';
    return _formatMMSS(_currentElapsedSeconds());
  }

  Color get statusColor {
    switch (status) {
      case 'firsthalf':
      case 'secondhalf':
      case 'live':
      case 'extra1running':
      case 'extra2running':
        return _FixtureCardColors.danger;
      case 'halftime':
        return _FixtureCardColors.gold;
      case 'fulltime':
      case 'finished':
      case 'ended':
        return _FixtureCardColors.success;
      case 'penaltiesdone':
        return _FixtureCardColors.violet;
      case 'notstarted':
      case 'upcoming':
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
