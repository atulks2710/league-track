import 'dart:async';
import 'dart:math';

import 'package:appdemo/real_knockout_tournament/knockoutplayers.dart';
import 'package:appdemo/real_knockout_tournament/knock_match_detail.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:confetti/confetti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

class KnockoutStatsScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> tournamentData;

  const KnockoutStatsScreen({
    super.key,
    required this.docId,
    required this.tournamentData,
  });

  @override
  State<KnockoutStatsScreen> createState() => _KnockoutStatsScreenState();
}

class _KnockoutStatsScreenState extends State<KnockoutStatsScreen>
    with SingleTickerProviderStateMixin {
  bool isHost = false;
  bool hasScheduled = false;
  String? currentStage;
  int selectedTab = 0;
  String? _champion;
  late final ConfettiController _confettiController;
  StreamSubscription<QuerySnapshot>? _matchesSub;

  final List<int> bracketSizes = [64, 32, 16, 8, 4, 2];
  final Map<int, String> stageNames = const {
    64: 'Round of 64',
    32: 'Round of 32',
    16: 'Round of 16',
    8: 'Quarterfinals',
    4: 'Semifinals',
    2: 'Final',
  };

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);

  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();

    final uid = FirebaseAuth.instance.currentUser?.uid;
    isHost = uid != null && uid == (widget.tournamentData['creatorId'] as String? ?? '');

    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _matchesSub = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('knockoutMatches')
        .snapshots()
        .listen(_onMatchesUpdate);

    _loadLatestStage();
  }

  @override
  void dispose() {
    _matchesSub?.cancel();
    _confettiController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadLatestStage() async {
    try {
      final coll = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('knockoutMatches');

      final snap = await coll.orderBy('createdAt', descending: true).limit(1).get();
      if (!mounted) return;
      if (snap.docs.isNotEmpty) {
        setState(() {
          hasScheduled = true;
          currentStage = snap.docs.first.data()['stage'] as String?;
        });
      }
    } catch (_) {
      // keep screen usable even if this fails
    }
  }

  bool _isPowerOfTwo(int n) => n > 1 && (n & (n - 1)) == 0;

  Future<void> _onSchedulePressed() async {
    try {
      final coll = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('knockoutMatches');
      if (!hasScheduled) {
        await _scheduleFirstRound(coll);
      } else {
        await _advanceToNextStage(coll);
      }
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _scheduleFirstRound(
    CollectionReference<Map<String, dynamic>> coll,
  ) async {
    final joinedSnap = await FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('joinedTeams')
        .get();

    final teams = joinedSnap.docs
        .map((d) => (d.data()['teamName'] as String? ?? '').trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final n = teams.length;
    if (!_isPowerOfTwo(n)) throw 'Need 2ⁿ teams to start; got $n';

    final stage = stageNames[n];
    if (stage == null) throw 'Unsupported bracket size: $n';

    final exist = await coll.where('stage', isEqualTo: stage).limit(1).get();
    if (exist.docs.isNotEmpty) throw '$stage already scheduled';

    final confirm = await _confirmDialog(
      title: 'Schedule $stage?',
      content: 'Pair $n teams randomly.',
    );
    if (confirm != true) return;

    teams.shuffle(Random());

    for (var i = 0; i < n; i += 2) {
      await coll.add({
        'teamA': teams[i],
        'teamB': teams[i + 1],
        'scoreA': 0,
        'scoreB': 0,
        'penaltyA': null,
        'penaltyB': null,
        'halfState': 'notStarted',
        'timerStart': null,
        'firstHalfMin': 45,
        'secondHalfMin': 45,
        'stage': stage,
        'metrics': {},
        'ended': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    if (!mounted) return;
    setState(() {
      hasScheduled = true;
      currentStage = stage;
    });
    _showSnack('$stage scheduled');
  }

  Future<void> _advanceToNextStage(
    CollectionReference<Map<String, dynamic>> coll,
  ) async {
    if (currentStage == null) throw 'No current stage to advance';

    final snap = await coll.where('stage', isEqualTo: currentStage).get();
    if (snap.docs.isEmpty) throw 'No matches found for $currentStage';

    final winners = <String>[];
    for (final d in snap.docs) {
      final data = d.data();
      final sA = data['scoreA'] as int? ?? 0;
      final sB = data['scoreB'] as int? ?? 0;
      final pA = data['penaltyA'] as int? ?? 0;
      final pB = data['penaltyB'] as int? ?? 0;

      late final String winner;
      if (sA > sB) {
        winner = data['teamA'] as String;
      } else if (sB > sA) {
        winner = data['teamB'] as String;
      } else if (pA > pB) {
        winner = data['teamA'] as String;
      } else if (pB > pA) {
        winner = data['teamB'] as String;
      } else {
        throw 'Match ${d.id} has no winner';
      }
      winners.add(winner);
    }

    final n = winners.length;
    if (!_isPowerOfTwo(n) || n < 2) {
      throw 'Insufficient winners to advance: $n';
    }

    final nextStage = stageNames[n];
    if (nextStage == null) throw 'Unsupported next stage for $n winners';

    final exist = await coll.where('stage', isEqualTo: nextStage).limit(1).get();
    if (exist.docs.isNotEmpty) throw '$nextStage already scheduled';

    final confirm = await _confirmDialog(
      title: 'Advance to $nextStage?',
      content: 'Create $nextStage from $n winners.',
    );
    if (confirm != true) return;

    for (var i = 0; i < n; i += 2) {
      await coll.add({
        'teamA': winners[i],
        'teamB': winners[i + 1],
        'scoreA': 0,
        'scoreB': 0,
        'penaltyA': null,
        'penaltyB': null,
        'halfState': 'notStarted',
        'timerStart': null,
        'firstHalfMin': 45,
        'secondHalfMin': 45,
        'stage': nextStage,
        'metrics': {},
        'ended': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    if (!mounted) return;
    setState(() => currentStage = nextStage);
    _showSnack('$nextStage scheduled');
  }

  Future<bool?> _confirmDialog({
    required String title,
    required String content,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          title,
          style: GoogleFonts.montserrat(
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        content: Text(
          content,
          style: GoogleFonts.montserrat(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
            ),
            child: const Text('Go'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _onMatchesUpdate(QuerySnapshot snap) {
    final finalStage = stageNames[2];
    if (finalStage == null) return;

    final finals = snap.docs.where((d) => (d.data() as Map<String, dynamic>)['stage'] == finalStage);
    if (finals.length == 1) {
      final data = finals.first.data() as Map<String, dynamic>;
      final ended = data['ended'] as bool? ?? false;
      if (ended && _champion == null) {
        final sA = data['scoreA'] as int? ?? 0;
        final sB = data['scoreB'] as int? ?? 0;
        final pA = data['penaltyA'] as int? ?? 0;
        final pB = data['penaltyB'] as int? ?? 0;

        late final String winner;
        if (sA > sB) {
          winner = data['teamA'] as String;
        } else if (sB > sA) {
          winner = data['teamB'] as String;
        } else if (pA > pB) {
          winner = data['teamA'] as String;
        } else {
          winner = data['teamB'] as String;
        }

        if (!mounted) return;
        setState(() => _champion = winner);
        _confettiController.play();
      }
    }
  }

  String _formatElapsed(Duration d) {
    final mm = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final ss = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String _computeStatus({
    required String halfState,
    required Duration elapsed,
    required bool ended,
    int? penA,
    int? penB,
  }) {
    final state = halfState.toLowerCase();

    if (ended) return 'Full Time';
    if (penA != null && penB != null) return 'Full Time';

    if (state.contains('running')) {
      final prefix = state.contains('extra') ? 'Live (ET)' : 'Live';
      return '$prefix - ${_formatElapsed(elapsed)}';
    }

    if (state.contains('break') || state.contains('half')) {
      if (state.contains('first') && !state.contains('extra')) {
        return 'Half Time';
      }
      if (state.contains('extra') && state.contains('first')) {
        return 'Extra Half Time';
      }
      return 'Full Time';
    }

    return 'VS';
  }

  List<Map<String, dynamic>> _sortedMatchDocs(List<QueryDocumentSnapshot> docs) {
    final parsed = <Map<String, dynamic>>[];
    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      parsed.add({
        ...data,
        '_id': doc.id,
      });
    }

    int rank(Map<String, dynamic> d) {
      final halfState = (d['halfState'] as String? ?? '').toLowerCase();
      final ended = d['ended'] as bool? ?? false;
      final isLive = halfState.contains('running');
      final isUpcoming = halfState == 'notstarted';
      final isFinished = ended || halfState.contains('done') || halfState == 'penaltiesdone';

      if (isLive) return 0;
      if (isUpcoming) return 1;
      if (isFinished) return 2;
      return 1;
    }

    parsed.sort((a, b) {
      final ra = rank(a);
      final rb = rank(b);
      if (ra != rb) return ra.compareTo(rb);

      final sa = a['stage'] as String? ?? '';
      final sb = b['stage'] as String? ?? '';
      final stageOrderA = bracketSizes.indexWhere((n) => stageNames[n] == sa);
      final stageOrderB = bracketSizes.indexWhere((n) => stageNames[n] == sb);
      if (stageOrderA != stageOrderB) return stageOrderA.compareTo(stageOrderB);

      final createdA = a['createdAt'] as Timestamp?;
      final createdB = b['createdAt'] as Timestamp?;
      final timeA = createdA?.millisecondsSinceEpoch ?? 0;
      final timeB = createdB?.millisecondsSinceEpoch ?? 0;
      return timeA.compareTo(timeB);
    });

    return parsed;
  }

  Widget _buildMatchesSection(List<QueryDocumentSnapshot> docs) {
    final sorted = _sortedMatchDocs(docs);

    final live = sorted.where((d) {
      final hs = (d['halfState'] as String? ?? '').toLowerCase();
      return hs.contains('running');
    }).toList();
    final upcoming = sorted.where((d) {
      final hs = (d['halfState'] as String? ?? '').toLowerCase();
      final ended = d['ended'] as bool? ?? false;
      return hs == 'notstarted' && !ended;
    }).toList();
    final finished = sorted.where((d) {
      final hs = (d['halfState'] as String? ?? '').toLowerCase();
      final ended = d['ended'] as bool? ?? false;
      return ended || hs.contains('done') || hs == 'penaltiesdone';
    }).toList();

    final ordered = [...live, ...upcoming, ...finished];
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final item in ordered) {
      final stage = item['stage'] as String? ?? 'Unknown';
      grouped.putIfAbsent(stage, () => []).add(item);
    }

    final orderedStages = bracketSizes
        .map((n) => stageNames[n])
        .where((s) => s != null && grouped.containsKey(s))
        .cast<String>()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (docs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: isHost
                  ? ElevatedButton(
                      onPressed: _onSchedulePressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _gold,
                        foregroundColor: Colors.black,
                      ),
                      child: const Text('Schedule First Round'),
                    )
                  : const Text('No matches scheduled yet.'),
            ),
          )
        else
          for (final stage in orderedStages) ...[
            _StageSection(
              stage: stage,
              subtitle: _stageSubtitle(stage),
              accent: _stageColor(stage),
              child: Column(
                children: [
                  for (final item in grouped[stage]!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildMatchCardFromMap(item),
                    ),
                ],
              ),
            ).animate().fadeIn(
                  duration: 360.ms,
                ).slideY(
                  begin: 0.06,
                  end: 0,
                  curve: Curves.easeOutCubic,
                  duration: 360.ms,
                ),
            const SizedBox(height: 14),
          ],
      ],
    );
  }

  Widget _buildMatchCardFromMap(Map<String, dynamic> d) {
    final teamA = d['teamA'] as String? ?? '';
    final teamB = d['teamB'] as String? ?? '';
    final scoreA = d['scoreA'] as int? ?? 0;
    final scoreB = d['scoreB'] as int? ?? 0;
    final penA = d['penaltyA'] as int?;
    final penB = d['penaltyB'] as int?;
    final motm = d['manOfTheMatch'] as String?;

    final halfState = d['halfState'] as String? ?? 'notStarted';
    final firstHalfMin = d['firstHalfMin'] as int? ?? 0;
    final secondHalfMin = d['secondHalfMin'] as int? ?? 0;
    final extraFirstMin = d['extraFirstMin'] as int? ?? 0;
    final extraSecondMin = d['extraSecondMin'] as int? ?? 0;
    final started = d['timerStart'] as Timestamp?;

    final elapsed = () {
      if (started != null && halfState.endsWith('running')) {
        final base = switch (halfState) {
          'secondRunning' => Duration(minutes: firstHalfMin),
          'extra1Running' => Duration(minutes: firstHalfMin + secondHalfMin),
          'extra2Running' => Duration(minutes: firstHalfMin + secondHalfMin + extraFirstMin),
          _ => Duration.zero,
        };
        return Duration(seconds: base.inSeconds + DateTime.now().difference(started.toDate()).inSeconds);
      }
      return Duration.zero;
    }();

    final ended = (d['ended'] as bool?) ?? false;
    final status = _computeStatus(
      halfState: halfState,
      elapsed: elapsed,
      ended: ended,
      penA: penA,
      penB: penB,
    );

    final rawMetrics = widget.tournamentData['tournamentMetrics'] as Map<String, dynamic>? ?? {};
    final matchMetrics = <String, bool>{};
    rawMetrics.forEach((k, v) {
      if (v is bool) matchMetrics[k] = v;
    });

    final isLive = halfState.toLowerCase().contains('running');
    final isUpcoming = halfState == 'notStarted';
    final isFT = ended || halfState.contains('Done') || halfState == 'penaltiesDone';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MatchDetailScreen(
                tournamentId: widget.docId,
                matchId: d['_id'] as String,
                isHost: isHost,
                matchMetrics: matchMetrics,
              ),
            ),
          );
        },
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
              color: isLive
                  ? _danger.withOpacity(0.40)
                  : isFT
                      ? _gold.withOpacity(0.18)
                      : Colors.white.withOpacity(0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.30),
                blurRadius: 20,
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
                    _ChipBadge(
                      text: isLive
                          ? 'LIVE'
                          : isFT
                              ? 'FT'
                              : isUpcoming
                                  ? 'UPCOMING'
                                  : 'MATCH',
                      color: isLive ? _danger : isFT ? _gold : _accent,
                      pulse: isLive,
                    ),
                    const SizedBox(width: 8),
                    _ChipBadge(
                      text: _stageLabel(d['stage'] as String? ?? 'Stage'),
                      color: _stageColor(d['stage'] as String? ?? 'Stage'),
                    ),
                    const Spacer(),
                    if (penA != null && penB != null) const _ChipBadge(text: 'PEN', color: _gold),
                    if (motm != null && motm.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      const _ChipBadge(text: 'MOTM', color: _violet),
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
                            teamA,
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
                          _TeamScore(score: scoreA, active: isLive),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        children: [
                          Text(
                            status,
                            style: GoogleFonts.montserrat(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isLive ? _danger : _accent,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white.withOpacity(0.08)),
                            ),
                            child: Text(
                              halfState.replaceAll('Running', '').replaceAll('Done', ''),
                              style: GoogleFonts.montserrat(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white70,
                              ),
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
                            teamB,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: GoogleFonts.bebasNeue(
                              fontSize: 24,
                              height: 0.95,
                              color: Colors.white,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _TeamScore(score: scoreB, active: isLive),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (isLive)
                  _LivePulseRow(elapsed: _formatElapsed(elapsed))
                else if (penA != null && penB != null)
                  _InfoRow(
                    icon: Icons.sports_soccer,
                    text: 'Penalties: $penA – $penB',
                  )
                else
                  _InfoRow(
                    icon: Icons.timelapse,
                    text: 'Tap to open match center',
                  ),
                if (motm != null && motm.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoRow(
                    icon: Icons.star,
                    text: 'Man of the Match: $motm',
                    accent: _gold,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget buildBracketTab() {
    final stream = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('knockoutMatches')
        .orderBy('createdAt')
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return Center(
            child: Text(
              'Bracket will appear after scheduling.',
              style: GoogleFonts.montserrat(color: Colors.white70),
            ),
          );
        }

        final grouped = <String, List<Map<String, dynamic>>>{};
        for (final doc in docs) {
          final data = doc.data() as Map<String, dynamic>;
          final stage = data['stage'] as String? ?? 'Stage';
          grouped.putIfAbsent(stage, () => []).add({
            ...data,
            '_id': doc.id,
          });
        }

        final orderedStages = bracketSizes
            .map((n) => stageNames[n])
            .where((s) => s != null && grouped.containsKey(s))
            .cast<String>()
            .toList();

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final stage in orderedStages) ...[
                _BracketColumn(
                  title: stage,
                  accent: _stageColor(stage),
                  cards: grouped[stage]!.map((data) {
                    final teamA = data['teamA'] as String? ?? '';
                    final teamB = data['teamB'] as String? ?? '';
                    final scoreA = data['scoreA'] as int? ?? 0;
                    final scoreB = data['scoreB'] as int? ?? 0;
                    final ended = data['ended'] as bool? ?? false;
                    final penA = data['penaltyA'] as int?;
                    final penB = data['penaltyB'] as int?;
                    final winner = data['winner'] as String?;

                    return _BracketMatchCard(
                      teamA: teamA,
                      teamB: teamB,
                      scoreA: scoreA,
                      scoreB: scoreB,
                      ended: ended,
                      penA: penA,
                      penB: penB,
                      winner: winner,
                      accent: _stageColor(stage),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MatchDetailScreen(
                              tournamentId: widget.docId,
                              matchId: data['_id'] as String,
                              isHost: isHost,
                              matchMetrics: const {},
                            ),
                          ),
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(width: 14),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget buildStatsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('knockoutMatches')
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snap.data!.docs;
        int totalMatches = docs.length;
        int liveMatches = 0;
        int finishedMatches = 0;
        int goals = 0;
        int penalties = 0;

        for (final doc in docs) {
          final data = doc.data() as Map<String, dynamic>;
          final halfState = (data['halfState'] as String? ?? '').toLowerCase();
          if (halfState.contains('running')) liveMatches++;
          if ((data['ended'] as bool? ?? false) || halfState.contains('done')) {
            finishedMatches++;
          }
          goals += (data['scoreA'] as int? ?? 0) + (data['scoreB'] as int? ?? 0);
          if (data['penaltyA'] != null && data['penaltyB'] != null) penalties++;
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _OverviewHero(
                title: widget.tournamentData['name']?.toString() ?? 'Knockout Tournament',
                currentStage: currentStage,
                totalMatches: totalMatches,
                liveMatches: liveMatches,
                finishedMatches: finishedMatches,
                goals: goals,
                penalties: penalties,
              ),
              const SizedBox(height: 14),
              _QuickGrid(
                children: [
                  _QuickMetric(label: 'Hosts', value: isHost ? 'You' : 'Viewer', icon: Icons.verified_user_outlined),
                  _QuickMetric(label: 'Bracket', value: hasScheduled ? 'Active' : 'Waiting', icon: Icons.account_tree_outlined),
                  _QuickMetric(label: 'Champion', value: _champion ?? '-', icon: Icons.emoji_events_outlined),
                  _QuickMetric(label: 'Stage', value: currentStage ?? 'None', icon: Icons.layers_outlined),
                ],
              ),
              const SizedBox(height: 16),
              _SectionHeaderBar(
                title: 'Match Center',
                subtitle: 'Live matches first, then upcoming, then finished',
                accent: _accent,
              ),
              const SizedBox(height: 12),
              _buildMatchesSection(docs),
            ],
          ),
        );
      },
    );
  }
Widget buildMatchesTab() {
  return StreamBuilder<QuerySnapshot>(
    stream: FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('knockoutMatches')
        .snapshots(),
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return const Center(
          child: CircularProgressIndicator(),
        );
      }

      final docs = snapshot.data!.docs;

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        child: _buildMatchesSection(docs),
      );
    },
  );
}
  Color _stageColor(String stage) {
    switch (stage.toLowerCase()) {
      case 'final':
        return _gold;
      case 'semifinals':
        return _violet;
      case 'quarterfinals':
        return _accent;
      case 'round of 16':
      case 'round of 32':
      case 'round of 64':
        return _success;
      default:
        return _accent;
    }
  }

  String _stageLabel(String stage) {
    final key = stage.trim().toLowerCase();
    if (key == 'round of 64') return 'R64';
    if (key == 'round of 32') return 'R32';
    if (key == 'round of 16') return 'R16';
    if (key == 'quarterfinals') return 'QF';
    if (key == 'semifinals') return 'SF';
    if (key == 'final') return 'FINAL';
    return stage.toUpperCase();
  }

  String _stageSubtitle(String stage) {
    switch (stage.toLowerCase()) {
      case 'round of 64':
        return 'The first knockout battle';
      case 'round of 32':
        return 'Teams fighting for a place in the last 16';
      case 'round of 16':
        return 'The race to quarterfinal glory';
      case 'quarterfinals':
        return 'One step closer to the trophy';
      case 'semifinals':
        return 'Final four pressure';
      case 'final':
        return 'The championship decider';
      default:
        return 'Knockout stage';
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.tournamentData['name'] as String? ?? 'Knockout';
    final teamsRequired = widget.tournamentData['teamsRequired']?.toString() ?? '-';
    final format = widget.tournamentData['tournamentFormat']?.toString() ?? 'Knockout';
    final location = [
      widget.tournamentData['district']?.toString() ?? '',
      widget.tournamentData['state']?.toString() ?? '',
    ].where((e) => e.trim().isNotEmpty).join(', ');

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
            left: -60,
            child: _GlowBlob(color: _accent.withOpacity(0.14), size: 180),
          ),
          Positioned(
            top: 120,
            right: -50,
            child: _GlowBlob(color: _gold.withOpacity(0.12), size: 140),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: _TournamentHeader(
                    title: title,
                    location: location.isEmpty ? 'Knockout Tournament' : location,
                    teamsRequired: teamsRequired,
                    format: format,
                    hasScheduled: hasScheduled,
                    currentStage: currentStage,
                    liveController: _pulseController,
                    accent: _accent,
                    gold: _gold,
                    onActionPressed: isHost ? _onSchedulePressed : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _TabPill(
                        label: 'Matches',
                        selected: selectedTab == 0,
                        icon: Icons.sports_soccer,
                        onTap: () => setState(() => selectedTab = 0),
                      ),
                      const SizedBox(width: 10),
                      _TabPill(
                        label: 'Bracket',
                        selected: selectedTab == 1,
                        icon: Icons.account_tree_outlined,
                        onTap: () => setState(() => selectedTab = 1),
                      ),
                      const SizedBox(width: 10),
                      _TabPill(
                        label: 'Stats',
                        selected: selectedTab == 2,
                        icon: Icons.analytics_outlined,
                        onTap: () => setState(() => selectedTab = 2),
                      ),
                      const SizedBox(width: 10),
                      _TabPill(
                        label: 'Players',
                        selected: selectedTab == 3,
                        icon: Icons.groups_rounded,
                        onTap: () => setState(() => selectedTab = 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (_champion != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: _ChampionCard(
                      champion: _champion!,
                      accent: _gold,
                    ).animate().fadeIn(duration: 400.ms).slideY(
                          begin: -0.1,
                          end: 0,
                          duration: 400.ms,
                          curve: Curves.easeOutCubic,
                        ),
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                      child: AnimatedSwitcher(
  duration: const Duration(milliseconds: 280),
  child: KeyedSubtree(
    key: ValueKey(selectedTab),
    child: switch (selectedTab) {
      0 => buildMatchesTab(),
      1 => buildBracketTab(),
      2 => buildStatsTab(),
      3 => KnockoutPlayersScreen(docId: widget.docId),
      _ => buildMatchesTab(),
    },
  ),
),
                      ),
                      if (_champion != null)
                        Align(
                          alignment: Alignment.topCenter,
                          child: ConfettiWidget(
                            confettiController: _confettiController,
                            blastDirectionality: BlastDirectionality.explosive,
                            shouldLoop: false,
                            colors: const [
                              Colors.green,
                              Colors.blue,
                              Colors.pink,
                              Colors.orange,
                              Colors.purple,
                              Colors.amber,
                            ],
                            emissionFrequency: 0.05,
                            numberOfParticles: 30,
                            maxBlastForce: 20,
                            minBlastForce: 5,
                            gravity: 0.3,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: isHost
          ? FloatingActionButton.extended(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              onPressed: _onSchedulePressed,
              icon: Icon(hasScheduled ? Icons.trending_up : Icons.schedule),
              label: Text(!hasScheduled ? 'Schedule' : 'Advance'),
            )
          : null,
    );
  }
}

class _TournamentHeader extends StatelessWidget {
  final String title;
  final String location;
  final String teamsRequired;
  final String format;
  final bool hasScheduled;
  final String? currentStage;
  final AnimationController liveController;
  final Color accent;
  final Color gold;
  final VoidCallback? onActionPressed;
static const _violet = Color(0xFF9B59B6);
static const _danger = Color(0xFFE74C3C);
static const _success = Color(0xFF27AE60);
  const _TournamentHeader({
    required this.title,
    required this.location,
    required this.teamsRequired,
    required this.format,
    required this.hasScheduled,
    required this.currentStage,
    required this.liveController,
    required this.accent,
    required this.gold,
    required this.onActionPressed,
  });

  @override
  Widget build(BuildContext context) {
    final stage = currentStage ?? 'Awaiting Schedule';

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
              top: -30,
              right: -35,
              child: _GlowBlob(color: accent.withOpacity(0.12), size: 120),
            ),
            Positioned(
              bottom: -40,
              left: -40,
              child: _GlowBlob(color: gold.withOpacity(0.10), size: 110),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [accent.withOpacity(0.32), accent.withOpacity(0.08)],
                        ),
                        border: Border.all(color: accent.withOpacity(0.18)),
                      ),
                      child: const Icon(Icons.emoji_events_outlined, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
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
                            location,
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
                    if (onActionPressed != null)
                      _TopActionIcon(
                        icon: hasScheduled ? Icons.trending_up : Icons.schedule,
                        onTap: onActionPressed!,
                        color: gold,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _HeaderPill(
                      icon: Icons.layers_outlined,
                      label: stage,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    _HeaderPill(
                      icon: Icons.format_list_numbered,
                      label: '$teamsRequired Teams',
                      color: gold,
                    ),
                    const SizedBox(width: 8),
                    _HeaderPill(
                      icon: Icons.sports_soccer,
                      label: format,
                      color: _violet,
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
                        animation: liveController,
                        builder: (_, __) {
                          final t = liveController.value;
                          final scale = 0.92 + (sin(t * pi * 2).abs() * 0.12);
                          return Transform.scale(
                            scale: scale,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: hasScheduled ? _success : _danger,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (hasScheduled ? _success : _danger).withOpacity(0.30),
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
                          hasScheduled
                              ? 'Live knockout system is active'
                              : 'Ready to schedule the first round',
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
}

class _TopActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _TopActionIcon({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.08),
            border: Border.all(color: color.withOpacity(0.18)),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _HeaderPill({required this.icon, required this.label, required this.color});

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

class _ChipBadge extends StatelessWidget {
  final String text;
  final Color color;
  final bool pulse;

  const _ChipBadge({
    required this.text,
    required this.color,
    this.pulse = false,
  });

  const _ChipBadge._internal({
    required this.text,
    required this.color,
    required this.pulse,
  });

  const _ChipBadge.live({required String text, required Color color})
      : this._internal(text: text, color: color, pulse: true);

  const _ChipBadge.static({required String text, required Color color})
      : this._internal(text: text, color: color, pulse: false);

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
      opacity: 0.85,
      duration: const Duration(milliseconds: 600),
      child: content,
    );
  }
}

class _TeamScore extends StatelessWidget {
  final int score;
  final bool active;

  const _TeamScore({required this.score, required this.active});

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: active ? 1.05 : 1.0,
      duration: const Duration(milliseconds: 250),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? Colors.white.withOpacity(0.10) : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Text(
          '$score',
          style: GoogleFonts.bebasNeue(
            fontSize: 26,
            color: Colors.white,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color accent;

  const _InfoRow({required this.icon, required this.text, this.accent = Colors.white70});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.montserrat(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _LivePulseRow extends StatelessWidget {
  final String elapsed;
static const Color _danger = Color(0xFFE74C3C);
  const _LivePulseRow({required this.elapsed});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          const Icon(Icons.circle, size: 10, color: _danger),
          const SizedBox(width: 8),
          Text(
            'LIVE',
            style: GoogleFonts.montserrat(
              color: _danger,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Elapsed: $elapsed',
              style: GoogleFonts.montserrat(
                color: Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StageSection extends StatelessWidget {
  final String stage;
  final String subtitle;
  final Color accent;
  final Widget child;

  const _StageSection({
    required this.stage,
    required this.subtitle,
    required this.accent,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 24,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stage,
                          style: GoogleFonts.bebasNeue(
                            fontSize: 28,
                            color: Colors.white,
                            letterSpacing: 1.3,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: GoogleFonts.montserrat(
                            color: Colors.white70,
                            fontSize: 12.2,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.rocket_launch_outlined, color: accent, size: 18),
                ],
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _BracketColumn extends StatelessWidget {
  final String title;
  final Color accent;
  final List<Widget> cards;

  const _BracketColumn({
    required this.title,
    required this.accent,
    required this.cards,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 290,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: accent.withOpacity(0.16),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: accent.withOpacity(0.20)),
            ),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final card in cards) ...[
            card,
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _BracketMatchCard extends StatelessWidget {
  final String teamA;
  final String teamB;
  final int scoreA;
  final int scoreB;
  final bool ended;
  final int? penA;
  final int? penB;
  final String? winner;
  final Color accent;
  final VoidCallback onTap;

  const _BracketMatchCard({
    required this.teamA,
    required this.teamB,
    required this.scoreA,
    required this.scoreB,
    required this.ended,
    required this.penA,
    required this.penB,
    required this.winner,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isWinnerA = winner != null && winner == teamA;
    final isWinnerB = winner != null && winner == teamB;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.white.withOpacity(0.05),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _BracketTeamRow(
                      team: teamA,
                      score: scoreA,
                      winner: isWinnerA,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      ended ? 'FT' : 'VS',
                      style: GoogleFonts.montserrat(
                        color: accent,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _BracketTeamRow(
                      team: teamB,
                      score: scoreB,
                      winner: isWinnerB,
                      alignRight: true,
                    ),
                  ),
                ],
              ),
              if (penA != null && penB != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Penalties: $penA – $penB',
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
    );
  }
}

class _BracketTeamRow extends StatelessWidget {
  final String team;
  final int score;
  final bool winner;
  final bool alignRight;

  const _BracketTeamRow({
    required this.team,
    required this.score,
    required this.winner,
    this.alignRight = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.montserrat(
      color: winner ? Colors.white : Colors.white70,
      fontWeight: winner ? FontWeight.w800 : FontWeight.w600,
      fontSize: 12.5,
    );

    final row = Row(
      mainAxisAlignment: alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (alignRight) ...[
          _ScoreBubble(score: score, winner: winner),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            team,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: alignRight ? TextAlign.right : TextAlign.left,
            style: style,
          ),
        ),
        if (!alignRight) ...[
          const SizedBox(width: 8),
          _ScoreBubble(score: score, winner: winner),
        ],
      ],
    );

    return AnimatedScale(
      scale: winner ? 1.02 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: row,
    );
  }
}

class _ScoreBubble extends StatelessWidget {
  final int score;
  final bool winner;
static const Color _gold = Color(0xFFFFC107);
  const _ScoreBubble({required this.score, required this.winner});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: winner ? _gold.withOpacity(0.20) : Colors.white.withOpacity(0.08),
        shape: BoxShape.circle,
        border: Border.all(
          color: winner ? _gold.withOpacity(0.24) : Colors.white.withOpacity(0.10),
        ),
      ),
      child: Text(
        '$score',
        style: GoogleFonts.bebasNeue(
          color: Colors.white,
          fontSize: 18,
        ),
      ),
    );
  }
}

class _OverviewHero extends StatelessWidget {
  final String title;
  final String? currentStage;
  final int totalMatches;
  final int liveMatches;
  final int finishedMatches;
  final int goals;
  final int penalties;
static const Color _accent = Color(0xFF9C27B0);
static const Color _gold = Color(0xFFFFC107);
  const _OverviewHero({
    required this.title,
    required this.currentStage,
    required this.totalMatches,
    required this.liveMatches,
    required this.finishedMatches,
    required this.goals,
    required this.penalties,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF101C2C), Color(0xFF0B1624)],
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
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _gold.withOpacity(0.28),
                      _accent.withOpacity(0.10),
                    ],
                  ),
                ),
                child: const Icon(Icons.emoji_events_outlined, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 32,
                        color: Colors.white,
                        letterSpacing: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      currentStage == null ? 'No stage yet' : currentStage!,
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
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _HeroStat(label: 'Matches', value: '$totalMatches', icon: Icons.sports_soccer),
              _HeroStat(label: 'Live', value: '$liveMatches', icon: Icons.circle),
              _HeroStat(label: 'Finished', value: '$finishedMatches', icon: Icons.check_circle_outline),
              _HeroStat(label: 'Goals', value: '$goals', icon: Icons.sports_handball),
              _HeroStat(label: 'PEN', value: '$penalties', icon: Icons.sports_soccer_outlined),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
static const Color _gold = Color(0xFFFFC107);
  const _HeroStat({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _gold, size: 16),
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
                  height: 0.9,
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

class _QuickGrid extends StatelessWidget {
  final List<Widget> children;

  const _QuickGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 600;
        final itemWidth = wide ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in children) SizedBox(width: itemWidth, child: c),
          ],
        );
      },
    );
  }
}

class _QuickMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
static const Color _accent = Color(0xFF9C27B0);
  const _QuickMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withOpacity(0.05),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  _accent.withOpacity(0.22),
                  Colors.transparent,
                ],
              ),
            ),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: GoogleFonts.bebasNeue(
                    fontSize: 26,
                    color: Colors.white,
                    height: 0.95,
                  ),
                ),
                Text(
                  label,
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
    );
  }
}

class _SectionHeaderBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;

  const _SectionHeaderBar({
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

class _ChampionCard extends StatelessWidget {
  final String champion;
  final Color accent;

  const _ChampionCard({
    required this.champion,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            accent.withOpacity(0.20),
            Colors.white.withOpacity(0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: accent.withOpacity(0.22)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withOpacity(0.18),
            ),
            child: const Icon(Icons.emoji_events, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Champion',
                  style: GoogleFonts.montserrat(
                    color: Colors.white70,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  champion,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.bebasNeue(
                    color: Colors.white,
                    fontSize: 28,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;
static const Color _gold = Color(0xFFFFC107);
  const _TabPill({
    required this.label,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: selected ? _gold.withOpacity(0.16) : Colors.white.withOpacity(0.05),
              border: Border.all(
                color: selected ? _gold.withOpacity(0.24) : Colors.white.withOpacity(0.08),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: selected ? _gold : Colors.white70),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.montserrat(
                      color: Colors.white,
                      fontSize: 11.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowBlob({required this.color, required this.size});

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
