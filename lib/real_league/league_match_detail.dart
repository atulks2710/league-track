import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class LeagueMatchDetailScreen extends StatefulWidget {
  final String tournamentId;
  final String fixtureId;
  final Map<String, dynamic> tournamentData;

  const LeagueMatchDetailScreen({
    super.key,
    required this.tournamentId,
    required this.fixtureId,
    required this.tournamentData,
  });

  @override
  State<LeagueMatchDetailScreen> createState() =>
      _LeagueMatchDetailScreenState();
}

class _LeagueMatchDetailScreenState extends State<LeagueMatchDetailScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  late final DocumentReference<Map<String, dynamic>> _fixtureRef;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _matchSub;

  final TextEditingController _homeScoreCtrl = TextEditingController();
  final TextEditingController _awayScoreCtrl = TextEditingController();
  final FocusNode _homeScoreFocus = FocusNode();
  final FocusNode _awayScoreFocus = FocusNode();

  final Map<String, int> _homeMetrics = {};
  final Map<String, int> _awayMetrics = {};

  final ValueNotifier<int> _clockTick = ValueNotifier<int>(0);

  Timer? _ticker;
  bool isHost = false;
  bool _initialized = false;
  bool _pointsApplyTriggered = false;
  bool _busyTransition = false;
  bool _loadingDoc = true;
  bool _voiceEnabled = true;

  Map<String, dynamic> _latestData = {};
  List<Map<String, dynamic>> _goalEvents = [];
  String _teamHome = 'Home';
  String _teamAway = 'Away';
  String? _winnerTeam;
  String? _manOfTheMatch;
  bool _ended = false;
  bool _detailsExpanded = true;

  Duration _elapsed = Duration.zero;
  Duration _baseElapsed = Duration.zero;

  int _firstHalfMin = 0;
  int _secondHalfMin = 0;
  int _extraFirstMin = 0;
  int _extraSecondMin = 0;

  String _halfState = 'notStarted';
  int? _penaltyA;
  int? _penaltyB;

  bool _pulseHome = false;
  bool _pulseAway = false;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);
  static const Color _softBlue = Color(0xFF4DD0E1);

  @override
  void initState() {
    super.initState();

    _fixtureRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('fixtures')
        .doc(widget.fixtureId);

    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final creatorId = widget.tournamentData['creatorId'] as String? ?? '';
    isHost = uid.isNotEmpty && uid == creatorId;

    _matchSub = _fixtureRef.snapshots().listen(_onMatchUpdate);

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _clockTick.value++;
      _autoAdvanceIfNeeded();
    });
  }

  @override
  void dispose() {
    _matchSub?.cancel();
    _ticker?.cancel();
    _clockTick.dispose();
    _homeScoreCtrl.dispose();
    _awayScoreCtrl.dispose();
    _homeScoreFocus.dispose();
    _awayScoreFocus.dispose();
    super.dispose();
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

  String _formatMMSS(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  bool _isRunning(String status) {
    return status == 'firstHalf' || status == 'secondHalf' || status == 'halfTime';
  }

  int _computeDisplayElapsed(Map<String, dynamic> data) {
    final status = data['matchStatus'] as String? ?? 'notStarted';
    final firstHalf = (data['firstHalfDuration'] is num)
        ? (data['firstHalfDuration'] as num).toInt()
        : 45;
    final secondHalf = (data['secondHalfDuration'] is num)
        ? (data['secondHalfDuration'] as num).toInt()
        : 45;
    final phaseTs = data['phaseStart'] as Timestamp?;
    final phaseStart = phaseTs?.toDate();
    final persisted = (data['elapsedSeconds'] is num)
        ? (data['elapsedSeconds'] as num).toInt()
        : 0;

    if (_isRunning(status) && phaseStart != null) {
      final added = DateTime.now().difference(phaseStart).inSeconds;
      final totalTarget = (firstHalf + secondHalf) * 60;
      return (persisted + added).clamp(0, totalTarget);
    }

    return persisted;
  }

  String _statusLabel(String status) {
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

  Color _statusColor(String status) {
    switch (status) {
      case 'firstHalf':
      case 'secondHalf':
        return _danger;
      case 'halfTime':
        return _gold;
      case 'fullTime':
        return _success;
      case 'notStarted':
      default:
        return const Color(0xFF8A94B8);
    }
  }

  void _syncControllers(Map<String, dynamic> data) {
    final curHome = _toInt(data['scoreHome']);
    final curAway = _toInt(data['scoreAway']);

    if (!_homeScoreFocus.hasFocus && _homeScoreCtrl.text != curHome.toString()) {
      _homeScoreCtrl.text = curHome.toString();
    }
    if (!_awayScoreFocus.hasFocus && _awayScoreCtrl.text != curAway.toString()) {
      _awayScoreCtrl.text = curAway.toString();
    }

    _homeMetrics
      ..clear()
      ..addAll(((data['metricsHome'] as Map<String, dynamic>?) ?? {}).map(
        (key, value) => MapEntry(key, _toInt(value)),
      ));

    _awayMetrics
      ..clear()
      ..addAll(((data['metricsAway'] as Map<String, dynamic>?) ?? {}).map(
        (key, value) => MapEntry(key, _toInt(value)),
      ));
  }

  void _onMatchUpdate(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) {
      if (!mounted) return;
      setState(() => _loadingDoc = false);
      return;
    }

    final data = snap.data() ?? {};
    final status = data['matchStatus'] as String? ?? 'notStarted';
    final phaseTs = data['phaseStart'] as Timestamp?;

    if (!mounted) return;
    setState(() {
      _loadingDoc = false;
      _latestData = data;
      _teamHome = (data['teamHome'] ?? '').toString().trim().isEmpty
          ? 'Home'
          : data['teamHome'].toString();
      _teamAway = (data['teamAway'] ?? '').toString().trim().isEmpty
          ? 'Away'
          : data['teamAway'].toString();
      _winnerTeam = (data['winner'] ?? '').toString().trim().isEmpty
          ? null
          : data['winner'].toString();
      _manOfTheMatch = (data['manOfTheMatch'] ?? '').toString().trim().isEmpty
          ? null
          : data['manOfTheMatch'].toString();
      _ended = data['isEnded'] as bool? ?? data['ended'] as bool? ?? false;
      _firstHalfMin = data['firstHalfDuration'] as int? ?? 45;
      _secondHalfMin = data['secondHalfDuration'] as int? ?? 45;
      _extraFirstMin = data['extraFirstMin'] as int? ?? 0;
      _extraSecondMin = data['extraSecondMin'] as int? ?? 0;
      _halfState = status;
      _penaltyA = data['penaltyA'] as int?;
      _penaltyB = data['penaltyB'] as int?;
      _goalEvents = ((data['goalEvents'] as List<dynamic>?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList()
        ..sort((a, b) {
          final ta = _toInt(a['minute']);
          final tb = _toInt(b['minute']);
          return ta.compareTo(tb);
        });

      _syncControllers(data);

      if (!_ended && phaseTs != null && _halfState.contains('Running')) {
        switch (_halfState) {
          case 'secondRunning':
            _baseElapsed = Duration(minutes: _firstHalfMin);
            break;
          case 'extra1Running':
            _baseElapsed = Duration(minutes: _firstHalfMin + _secondHalfMin);
            break;
          case 'extra2Running':
            _baseElapsed = Duration(
              minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin,
            );
            break;
          default:
            _baseElapsed = Duration.zero;
        }
        _startTicker(phaseTs.toDate());
      } else {
        _ticker?.cancel();
        if (_halfState == 'firstDone') {
          _elapsed = Duration(minutes: _firstHalfMin);
        } else if (_halfState == 'secondDone') {
          _elapsed = Duration(minutes: _firstHalfMin + _secondHalfMin);
        } else if (_halfState == 'extra1Done') {
          _elapsed = Duration(
            minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin,
          );
        } else if (_halfState == 'extra2Done') {
          _elapsed = Duration(
            minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin + _extraSecondMin,
          );
        }
      }

      _initialized = true;
    });
  }

  void _startTicker(DateTime start) {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }

      final diff = DateTime.now().difference(start);
      final total = _baseElapsed + diff;
      _elapsed = total;
      _clockTick.value++;

      if (_busyTransition) return;

      if (_halfState == 'firstRunning' &&
          total >= Duration(minutes: _firstHalfMin)) {
        _busyTransition = true;
        t.cancel();
        _fixtureRef.update({'matchStatus': 'halfTime'}).whenComplete(() {
          _busyTransition = false;
        });
      } else if (_halfState == 'secondRunning' &&
          total >= Duration(minutes: _firstHalfMin + _secondHalfMin)) {
        _busyTransition = true;
        t.cancel();
        _fixtureRef.update({'matchStatus': 'fullTime'}).whenComplete(() async {
          _busyTransition = false;
          await _applyFinalResultToPointsTable();
        });
      } else if (_halfState == 'extra1Running' &&
          total >= Duration(
            minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin,
          )) {
        _busyTransition = true;
        t.cancel();
        _fixtureRef.update({'matchStatus': 'extra1Done'}).whenComplete(() {
          _busyTransition = false;
        });
      } else if (_halfState == 'extra2Running' &&
          total >= Duration(
            minutes: _firstHalfMin +
                _secondHalfMin +
                _extraFirstMin +
                _extraSecondMin,
          )) {
        _busyTransition = true;
        t.cancel();
        _fixtureRef.update({'matchStatus': 'fullTime'}).whenComplete(() async {
          _busyTransition = false;
          await _applyFinalResultToPointsTable();
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final metricsConfig =
        widget.tournamentData['tournamentMetrics'] as Map<String, dynamic>? ?? {};

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: _loadingDoc
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildTopHeader(),
                          const SizedBox(height: 14),
                          _buildScoreboardCard(metricsConfig),
                          const SizedBox(height: 14),
                          _buildMetricsCard(metricsConfig),
                          const SizedBox(height: 14),
                          _buildSummaryCard(),
                          const SizedBox(height: 14),
                          if (_manOfTheMatch != null) ...[
                            _buildMotmCard(),
                            const SizedBox(height: 14),
                          ],
                          if (_winnerTeam != null) ...[
                            _buildWinnerCard(),
                            const SizedBox(height: 14),
                          ],
                        ],
                      ),
                    ),
                  ),
                  _buildBottomBar(),
                ],
              ),
      ),
    );
  }

  Widget _buildTopHeader() {
    final title = widget.tournamentData['name'] as String? ?? 'League Match';
    final teamsRequired = widget.tournamentData['teamsRequired']?.toString() ?? '-';
    final format = widget.tournamentData['tournamentFormat']?.toString() ?? 'League';
    final location = [
      widget.tournamentData['district']?.toString() ?? '',
      widget.tournamentData['state']?.toString() ?? '',
    ].where((e) => e.trim().isNotEmpty).join(', ');

    return Container(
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
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => Navigator.maybePop(context),
                  child: Container(
                    width: 44,
                    height: 44,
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
                      _accent.withOpacity(0.34),
                      _accent.withOpacity(0.10),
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
              _statusBadge(
                label: _statusLabel(_halfState),
                color: _statusColor(_halfState),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _topChip(Icons.groups_rounded, '$teamsRequired Teams', _accent),
              const SizedBox(width: 8),
              _topChip(Icons.flag_circle_outlined, format, _gold),
              const SizedBox(width: 8),
              ValueListenableBuilder<int>(
                valueListenable: _clockTick,
                builder: (_, __, ___) {
                  final status = _latestData['matchStatus'] as String? ?? 'notStarted';
                  final timerLabel = status == 'notStarted'
                      ? 'VS'
                      : status == 'halfTime'
                          ? 'Half Time'
                          : status == 'fullTime'
                              ? 'Full Time'
                              : _formatMMSS(_computeDisplayElapsed(_latestData));
                  return _topChip(Icons.schedule_rounded, timerLabel, _success);
                },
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
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.88, end: 1.0),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeInOut,
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: (_halfState.contains('Running')) ? value : 1.0,
                      child: child,
                    );
                  },
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _halfState.contains('Running') ? _success : _gold,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (_halfState.contains('Running') ? _success : _gold)
                              .withOpacity(0.28),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _halfState.contains('Running')
                        ? 'Live fixtures are moving in real time'
                        : _ended
                            ? 'The match is complete'
                            : 'Tap start to begin the match',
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
    );
  }

  Widget _topChip(IconData icon, String label, Color color) {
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

  Widget _statusBadge({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Text(
        label,
        style: GoogleFonts.montserrat(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _scoreBubble(int score, {required bool pulse}) {
    return AnimatedScale(
      scale: pulse ? 1.16 : 1.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pulse ? Colors.white.withOpacity(0.14) : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: pulse ? _gold.withOpacity(0.55) : Colors.white.withOpacity(0.08),
            width: pulse ? 1.6 : 1.0,
          ),
          boxShadow: pulse
              ? [
                  BoxShadow(
                    color: _gold.withOpacity(0.35),
                    blurRadius: 20,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Text(
          '$score',
          style: GoogleFonts.bebasNeue(
            fontSize: 30,
            color: Colors.white,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }

  Widget _plusButton({required VoidCallback onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _success.withOpacity(0.12),
            border: Border.all(color: _success.withOpacity(0.22)),
          ),
          child: const Icon(Icons.add_rounded, color: _success, size: 18),
        ),
      ),
    );
  }

  String _goalEventText(Map<String, dynamic> event) {
    final minute = _toInt(event['minute']);
    final scorer = (event['scorer'] ?? '').toString().trim();
    final penalty = event['type']?.toString() == 'penalty';
    final ownGoal = event['type']?.toString() == 'ownGoal';
    final suffix = penalty
        ? ' (p)'
        : ownGoal
            ? ' (OG)'
            : '';
    return scorer.isEmpty ? "$minute'$suffix" : "$minute' $scorer$suffix";
  }

  Color _goalEventColor(Map<String, dynamic> event) {
    final type = event['type']?.toString() ?? 'normal';
    if (type == 'ownGoal') return _danger;
    if (type == 'penalty') return _gold;
    return _softBlue;
  }

  Widget _teamGoalList(String teamName) {
    final list = _goalEvents.where((e) => (e['team'] ?? '').toString() == teamName).toList();
    if (list.isEmpty) {
      return Text(
        'No goals yet',
        style: GoogleFonts.montserrat(
          color: Colors.white54,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    final limited = list.length > 4 ? list.take(4).toList() : list;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final event in limited)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              _goalEventText(event),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.montserrat(
                fontSize: 11.4,
                color: _goalEventColor(event),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (list.length > 4)
          Text(
            '+${list.length - 4} more',
            style: GoogleFonts.montserrat(
              fontSize: 11,
              color: Colors.white54,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  Widget _buildScoreboardCard(Map<String, dynamic> metricsConfig) {
    final scoreHome = _toInt(_homeScoreCtrl.text);
    final scoreAway = _toInt(_awayScoreCtrl.text);
    final status = _latestData['matchStatus'] as String? ?? 'notStarted';
    final live = _isRunning(status);
    final timerLabel = status == 'notStarted'
        ? 'VS'
        : status == 'halfTime'
            ? 'HALF TIME'
            : status == 'fullTime'
                ? 'FULL TIME'
                : _formatMMSS(_computeDisplayElapsed(_latestData));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.97),
            const Color(0xFF0B1624).withOpacity(0.97),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: live ? _danger.withOpacity(0.16) : _accent.withOpacity(0.10),
            blurRadius: 28,
            spreadRadius: 1.2,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _statusBadge(label: live ? 'LIVE' : _ended ? 'FULL TIME' : 'MATCH', color: live ? _danger : _accent),
              const SizedBox(width: 8),
              _statusBadge(
                label: _penaltyA != null && _penaltyB != null ? 'PENALTIES' : _statusLabel(_halfState),
                color: _penaltyA != null && _penaltyB != null ? _violet : _gold,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isHost) ...[
                          _plusButton(onTap: () => _handleGoalTap(isTeamA: true)),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            _teamHome,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.bebasNeue(
                              color: Colors.white,
                              fontSize: 30,
                              height: 0.95,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _scoreBubble(scoreHome, pulse: _pulseHome),
                    const SizedBox(height: 10),
                    _teamGoalList(_teamHome),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      timerLabel,
                      style: GoogleFonts.montserrat(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'VS',
                    style: GoogleFonts.montserrat(
                      color: live ? _danger : Colors.white54,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (_penaltyA != null && _penaltyB != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Pen ${_penaltyA!} - ${_penaltyB!}',
                      style: GoogleFonts.montserrat(
                        color: _violet,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _teamAway,
                            maxLines: 2,
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.bebasNeue(
                              color: Colors.white,
                              fontSize: 30,
                              height: 0.95,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        if (isHost) ...[
                          const SizedBox(width: 8),
                          _plusButton(onTap: () => _handleGoalTap(isTeamA: false)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    _scoreBubble(scoreAway, pulse: _pulseAway),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _teamGoalList(_teamAway),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Row(
              children: [
                Icon(
                  live ? Icons.circle : Icons.circle_outlined,
                  size: 12,
                  color: live ? _success : Colors.white54,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    live
                        ? 'Live fixtures are moving in real time'
                        : _ended
                            ? 'The match is complete'
                            : 'Tap start to begin the match',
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
    );
  }

  Widget _miniMetricRow(String metric, {required bool showHostActions}) {
    final aKey = '${metric}A';
    final bKey = '${metric}B';
    final aVal = _homeMetrics[aKey] ?? 0;
    final bVal = _awayMetrics[bKey] ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(
        children: [
          if (showHostActions)
            _smallPlusButton(onTap: () => _incrementMetric(metric, true)),
          if (showHostActions) const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _teamHome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.2,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '$aVal',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 24,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              metric,
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _teamAway,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: GoogleFonts.montserrat(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.2,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '$bVal',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 24,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showHostActions) const SizedBox(width: 8),
          if (showHostActions)
            _smallPlusButton(onTap: () => _incrementMetric(metric, false)),
        ],
      ),
    );
  }

  Widget _smallPlusButton({required VoidCallback onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 18),
        ),
      ),
    );
  }

  Widget _buildMetricsCard(Map<String, dynamic> metricsConfig) {
    final metrics = metricsConfig.entries.where((e) => e.value == true).map((e) => e.key).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2C).withOpacity(0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _accent.withOpacity(0.14),
                ),
                child: const Icon(Icons.analytics_outlined, color: _accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Match Metrics',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 26,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      isHost ? 'Host controls enabled' : 'View only',
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (isHost)
                TextButton(
                  onPressed: _saveScoreAndMetrics,
                  child: Text(
                    'SAVE STATS',
                    style: GoogleFonts.montserrat(
                      fontWeight: FontWeight.w800,
                      color: _gold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (metrics.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No stats enabled for this tournament.',
                style: GoogleFonts.montserrat(
                  color: Colors.white70,
                  fontStyle: FontStyle.italic,
                ),
              ),
            )
          else
            ...metrics.map(
              (metric) => _miniMetricRow(metric, showHostActions: isHost && !_ended),
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final status = _latestData['matchStatus'] as String? ?? 'notStarted';
    final scoreHome = _toInt(_homeScoreCtrl.text);
    final scoreAway = _toInt(_awayScoreCtrl.text);
    final timerText = status == 'notStarted'
        ? '--:--'
        : status == 'halfTime'
            ? 'Half Time'
            : status == 'fullTime'
                ? 'Full Time'
                : _formatMMSS(_computeDisplayElapsed(_latestData));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2C).withOpacity(0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _accent.withOpacity(0.14),
                ),
                child: const Icon(Icons.info_outline_rounded, color: _accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Match Summary',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 26,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      'Quick live information',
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Column(
              children: [
                _summaryRow('Status', _statusLabel(status), Icons.flag_rounded, _statusColor(status)),
                const SizedBox(height: 8),
                _summaryRow('Timer', timerText, Icons.schedule_rounded, _gold),
                if (_winnerTeam != null) ...[
                  const SizedBox(height: 8),
                  _summaryRow('Winner', _winnerTeam!, Icons.emoji_events_outlined, _success),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: GoogleFonts.montserrat(
              color: Colors.white70,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMotmCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2C).withOpacity(0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _gold.withOpacity(0.18),
            ),
            child: const Icon(Icons.star_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Man of the Match',
                  style: GoogleFonts.bebasNeue(
                    fontSize: 26,
                    color: Colors.white,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _manOfTheMatch!,
                  style: GoogleFonts.montserrat(
                    color: Colors.white70,
                    fontSize: 12,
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

  Widget _buildWinnerCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2C).withOpacity(0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _success.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _success.withOpacity(0.18),
            ),
            child: const Icon(Icons.emoji_events, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Winner',
                  style: GoogleFonts.bebasNeue(
                    fontSize: 26,
                    color: Colors.white,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _winnerTeam!,
                  style: GoogleFonts.montserrat(
                    color: Colors.white70,
                    fontSize: 12,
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

  Widget _buildBottomBar() {
    if (!isHost) return const SizedBox.shrink();

    final status = _latestData['matchStatus'] as String? ?? 'notStarted';
    final scoreA = _toInt(_homeScoreCtrl.text);
    final scoreB = _toInt(_awayScoreCtrl.text);

    Widget mainButton;
    if (status == 'notStarted') {
      mainButton = _actionButton(
        label: 'Start Match',
        icon: Icons.play_arrow_rounded,
        color: _accent,
        foreground: Colors.black,
        onPressed: _promptDurations,
      );
    } else if (status == 'halfTime') {
      mainButton = _actionButton(
        label: 'Start 2nd Half',
        icon: Icons.skip_next_rounded,
        color: _accent,
        foreground: Colors.black,
        onPressed: _startSecondHalf,
      );
    } else if (status == 'secondHalf' && scoreA == scoreB) {
      mainButton = _actionButton(
        label: 'Start ET',
        icon: Icons.play_arrow_rounded,
        color: _gold,
        foreground: Colors.black,
        onPressed: _startExtraTime,
      );
    } else if (status == 'firstHalf' || status == 'secondHalf') {
      mainButton = _actionButton(
        label: 'Finish',
        icon: Icons.flag_rounded,
        color: _gold,
        foreground: Colors.black,
        onPressed: _finishMatch,
      );
    } else {
      mainButton = _actionButton(
        label: 'Match Finished',
        icon: Icons.check_circle_outline,
        color: Colors.white.withOpacity(0.10),
        foreground: Colors.white,
        onPressed: null,
      );
    }

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.all(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1624).withOpacity(0.98),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 500;
            if (narrow) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _actionButton(
                          label: 'Save Stats',
                          icon: Icons.save_outlined,
                          color: Colors.white.withOpacity(0.08),
                          foreground: Colors.white,
                          onPressed: _saveScoreAndMetrics,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: mainButton),
                    ],
                  ),
                ],
              );
            }

            return Row(
              children: [
                Expanded(
                  child: _actionButton(
                    label: 'Save Stats',
                    icon: Icons.save_outlined,
                    color: Colors.white.withOpacity(0.08),
                    foreground: Colors.white,
                    onPressed: _saveScoreAndMetrics,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: mainButton),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required Color foreground,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 50,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.montserrat(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: color,
          foregroundColor: foreground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Future<void> _saveScoreAndMetrics() async {
    if (!isHost) return;

    try {
      await _fixtureRef.update({
        'scoreHome': _toInt(_homeScoreCtrl.text),
        'scoreAway': _toInt(_awayScoreCtrl.text),
        'metricsHome': _homeMetrics,
        'metricsAway': _awayMetrics,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Match data saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save: $e')),
      );
    }
  }

  Future<void> _promptDurations() async {
    if (!isHost) return;

    final formKey = GlobalKey<FormState>();
    final firstCtrl = TextEditingController(text: '45');
    final secondCtrl = TextEditingController(text: '45');

    try {
      final result = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return AlertDialog(
            backgroundColor: _card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Start Match',
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Set half durations before kickoff.',
                    style: GoogleFonts.montserrat(color: Colors.white70),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: firstCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration('First Half Duration (min)'),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n <= 0) ? 'Enter a positive number' : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: secondCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration('Second Half Duration (min)'),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n <= 0) ? 'Enter a positive number' : null;
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (!(formKey.currentState?.validate() ?? false)) return;

                  final firstMin = int.tryParse(firstCtrl.text.trim()) ?? 45;
                  final secondMin = int.tryParse(secondCtrl.text.trim()) ?? 45;

                  await _fixtureRef.update({
                    'matchStatus': 'firstHalf',
                    'matchStartTime': FieldValue.serverTimestamp(),
                    'phaseStart': FieldValue.serverTimestamp(),
                    'firstHalfDuration': firstMin,
                    'secondHalfDuration': secondMin,
                    'elapsedSeconds': 0,
                    'pointsProcessed': false,
                  });

                  if (!ctx.mounted) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Start'),
              ),
            ],
          );
        },
      );

      if (result == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('First half started')),
        );
      }
    } finally {
      firstCtrl.dispose();
      secondCtrl.dispose();
    }
  }

  Future<void> _startSecondHalf() async {
    if (!isHost) return;

    try {
      final snap = await _fixtureRef.get();
      final doc = snap.data() as Map<String, dynamic>? ?? {};
      final persisted = _toInt(doc['elapsedSeconds']);

      await _fixtureRef.update({
        'matchStatus': 'secondHalf',
        'phaseStart': FieldValue.serverTimestamp(),
        'elapsedSeconds': persisted,
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start second half: $e')),
      );
    }
  }

  Future<void> _startExtraTime() async {
    if (!isHost) return;

    final snap = await _fixtureRef.get();
    final doc = snap.data() as Map<String, dynamic>? ?? {};
    final home = _toInt(doc['scoreHome']);
    final away = _toInt(doc['scoreAway']);
    if (home != away || _halfState != 'secondHalf') return;

    final firstCtr = TextEditingController(text: '15');
    final secondCtr = TextEditingController(text: '15');
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Set Extra Time Durations',
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: firstCtr,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDecoration('ET First Half (min)'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: secondCtr,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDecoration('ET Second Half (min)'),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start ET'),
            ),
          ],
        ),
      );
      if (ok != true) return;

      final ef = int.tryParse(firstCtr.text.trim()) ?? 15;
      final es = int.tryParse(secondCtr.text.trim()) ?? 15;
      await _fixtureRef.update({
        'extraFirstMin': ef,
        'extraSecondMin': es,
        'matchStatus': 'extra1Running',
        'phaseStart': FieldValue.serverTimestamp(),
      });
    } finally {
      firstCtr.dispose();
      secondCtr.dispose();
    }
  }

  Future<void> _finishMatch() async {
    if (!isHost) return;

    try {
      final snap = await _fixtureRef.get();
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final totalTarget = ((_toInt(data['firstHalfDuration']) + _toInt(data['secondHalfDuration']))
              .clamp(1, 1000)) *
          60;

      await _fixtureRef.update({
        'matchStatus': 'fullTime',
        'phaseEnd': FieldValue.serverTimestamp(),
        'elapsedSeconds': totalTarget,
        'phaseStart': FieldValue.delete(),
      });

      await _applyFinalResultToPointsTable();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Match finished and standings updated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to finish match: $e')),
      );
    }
  }

  Future<void> _applyFinalResultToPointsTable() async {
    final snap = await _fixtureRef.get();
    if (!snap.exists) return;

    final data = snap.data() as Map<String, dynamic>? ?? {};
    if ((data['matchStatus'] as String? ?? '') != 'fullTime') return;
    if (data['pointsProcessed'] == true) return;

    final homeTeamId = (data['teamHomeId'] as String?) ?? (data['teamHome'] as String?);
    final awayTeamId = (data['teamAwayId'] as String?) ?? (data['teamAway'] as String?);
    if (homeTeamId == null || awayTeamId == null) return;

    final homeGoals = _toInt(data['scoreHome']);
    final awayGoals = _toInt(data['scoreAway']);

    await Future.wait([
      _ensureTeamDoc(widget.tournamentId, homeTeamId, data['teamHome'] as String? ?? homeTeamId),
      _ensureTeamDoc(widget.tournamentId, awayTeamId, data['teamAway'] as String? ?? awayTeamId),
    ]);

    int homePts = 0;
    int awayPts = 0;
    int homeW = 0;
    int awayW = 0;
    int homeD = 0;
    int awayD = 0;
    int homeL = 0;
    int awayL = 0;

    if (homeGoals > awayGoals) {
      homePts = 3;
      homeW = 1;
      awayL = 1;
    } else if (homeGoals < awayGoals) {
      awayPts = 3;
      awayW = 1;
      homeL = 1;
    } else {
      homePts = 1;
      awayPts = 1;
      homeD = 1;
      awayD = 1;
    }

    await Future.wait([
      _applyDeltas(
        tournId: widget.tournamentId,
        teamId: homeTeamId,
        matchesPlayedDelta: 1,
        winsDelta: homeW,
        drawsDelta: homeD,
        lossesDelta: homeL,
        goalsForDelta: homeGoals,
        goalsAgainstDelta: awayGoals,
        pointsDelta: homePts,
        teamNameForMerge: data['teamHome'] as String?,
      ),
      _applyDeltas(
        tournId: widget.tournamentId,
        teamId: awayTeamId,
        matchesPlayedDelta: 1,
        winsDelta: awayW,
        drawsDelta: awayD,
        lossesDelta: awayL,
        goalsForDelta: awayGoals,
        goalsAgainstDelta: homeGoals,
        pointsDelta: awayPts,
        teamNameForMerge: data['teamAway'] as String?,
      ),
    ]);

    await _fixtureRef.update({'pointsProcessed': true});
  }

  Future<void> _ensureTeamDoc(String tournId, String teamId, String teamName) async {
    final ref = _db
        .collection('tournaments')
        .doc(tournId)
        .collection('pointsTable')
        .doc(teamId);

    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'teamName': teamName,
        'matchesPlayed': 0,
        'wins': 0,
        'draws': 0,
        'losses': 0,
        'goalsFor': 0,
        'goalsAgainst': 0,
        'points': 0,
      });
    }
  }

  Future<void> _applyDeltas({
    required String tournId,
    required String teamId,
    required int matchesPlayedDelta,
    required int winsDelta,
    required int drawsDelta,
    required int lossesDelta,
    required int goalsForDelta,
    required int goalsAgainstDelta,
    required int pointsDelta,
    String? teamNameForMerge,
  }) async {
    final FirebaseFirestore _db = FirebaseFirestore.instance;
    final ref = _db
        .collection('tournaments')
        .doc(tournId)
        .collection('pointsTable')
        .doc(teamId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        tx.set(ref, {
          'teamName': teamNameForMerge ?? teamId,
          'matchesPlayed': matchesPlayedDelta,
          'wins': winsDelta,
          'draws': drawsDelta,
          'losses': lossesDelta,
          'goalsFor': goalsForDelta,
          'goalsAgainst': goalsAgainstDelta,
          'points': pointsDelta,
        });
        return;
      }

      tx.update(ref, {
        'matchesPlayed': FieldValue.increment(matchesPlayedDelta),
        'wins': FieldValue.increment(winsDelta),
        'draws': FieldValue.increment(drawsDelta),
        'losses': FieldValue.increment(lossesDelta),
        'goalsFor': FieldValue.increment(goalsForDelta),
        'goalsAgainst': FieldValue.increment(goalsAgainstDelta),
        'points': FieldValue.increment(pointsDelta),
      });
    });
  }

  Future<List<_TeamPlayerChoice>> _loadPlayersForTeam(String teamName) async {
    final q = await _db
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('joinedTeams')
        .where('teamName', isEqualTo: teamName)
        .limit(1)
        .get();

    if (q.docs.isEmpty) return [];

    final data = q.docs.first.data();
    final rawPlayers = data['players'] as List<dynamic>? ?? [];

    final players = <_TeamPlayerChoice>[];
    for (var i = 0; i < rawPlayers.length; i++) {
      final raw = rawPlayers[i];
      if (raw is Map<String, dynamic>) {
        players.add(_TeamPlayerChoice(index: i, name: raw['name']?.toString() ?? 'Player ${i + 1}'));
      } else if (raw is Map) {
        final map = Map<String, dynamic>.from(raw.cast());
        players.add(_TeamPlayerChoice(index: i, name: map['name']?.toString() ?? 'Player ${i + 1}'));
      } else {
        players.add(_TeamPlayerChoice(index: i, name: 'Player ${i + 1}'));
      }
    }

    return players;
  }

  Future<_GoalType?> _chooseGoalType() async {
    return showDialog<_GoalType>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Choose Goal Type',
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                onTap: () => Navigator.pop(ctx, _GoalType.normal),
                leading: const Icon(Icons.sports_soccer, color: _success),
                title: Text(
                  'Normal Goal',
                  style: GoogleFonts.montserrat(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                onTap: () => Navigator.pop(ctx, _GoalType.penalty),
                leading: const Icon(Icons.sports, color: _gold),
                title: Text(
                  'Penalty Goal',
                  style: GoogleFonts.montserrat(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                onTap: () => Navigator.pop(ctx, _GoalType.ownGoal),
                leading: const Icon(Icons.error_outline, color: _danger),
                title: Text(
                  'Own Goal',
                  style: GoogleFonts.montserrat(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<String?> _pickPlayerDialog({
    required String title,
    required List<_TeamPlayerChoice> players,
    bool allowSkip = false,
    String skipLabel = 'No Assist',
  }) async {
    if (players.isEmpty && !allowSkip) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No players found for this team')),
      );
      return null;
    }

    String? selected;
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            title,
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: StatefulBuilder(
            builder: (context, setLocal) {
              return DropdownButtonFormField<String>(
                value: selected,
                isExpanded: true,
                items: players
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.name,
                        child: Text(
                          p.name,
                          style: GoogleFonts.montserrat(color: Colors.white),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setLocal(() => selected = value),
                decoration: _inputDecoration('Choose player'),
                dropdownColor: _card,
                style: GoogleFonts.montserrat(color: Colors.white),
              );
            },
          ),
          actions: [
            if (allowSkip)
              TextButton(
                onPressed: () => Navigator.pop(ctx, ''),
                child: Text(skipLabel),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (selected != null && selected!.isNotEmpty) {
                  Navigator.pop(ctx, selected);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleGoalTap({required bool isTeamA}) async {
    if (!isHost || _ended) return;

    final status = _latestData['matchStatus'] as String? ?? 'notStarted';
    if (status == 'notStarted' || status == 'fullTime') return;

    final goalType = await _chooseGoalType();
    if (goalType == null) return;

    final scoringTeam = isTeamA ? _teamHome : _teamAway;
    final opponentTeam = isTeamA ? _teamAway : _teamHome;

    final scoringPlayers = await _loadPlayersForTeam(scoringTeam);
    final opponentPlayers = await _loadPlayersForTeam(opponentTeam);

    String? scorer;
    String type = 'normal';

    if (goalType == _GoalType.ownGoal) {
      scorer = await _pickPlayerDialog(
        title: 'Select Own Goal Player',
        players: opponentPlayers,
      );
      if (scorer == null || scorer.isEmpty) return;
      type = 'ownGoal';
    } else if (goalType == _GoalType.penalty) {
      scorer = await _pickPlayerDialog(
        title: 'Select Penalty Scorer',
        players: scoringPlayers,
      );
      if (scorer == null || scorer.isEmpty) return;
      type = 'penalty';
    } else {
      scorer = await _pickPlayerDialog(
        title: 'Select Goal Scorer',
        players: scoringPlayers,
      );
      if (scorer == null || scorer.isEmpty) return;
      type = 'normal';
    }

    await _registerGoal(
      scoringTeam: scoringTeam,
      scorer: scorer,
      type: type,
    );
  }

  Future<void> _registerGoal({
    required String scoringTeam,
    required String scorer,
    required String type,
  }) async {
    if (_ended) return;

    final isHome = scoringTeam == _teamHome;
    final minute = _computeDisplayElapsed(_latestData) ~/ 60 + 1;

    final event = <String, dynamic>{
      'team': scoringTeam,
      'scorer': scorer,
      'minute': minute,
      'type': type,
      'timestamp': FieldValue.serverTimestamp(),
    };

    final updates = <String, dynamic>{
      isHome ? 'scoreHome' : 'scoreAway': FieldValue.increment(1),
      'goalEvents': FieldValue.arrayUnion([event]),
    };

    await _fixtureRef.update(updates);

    if (!mounted) return;

    setState(() {
      if (isHome) {
        _pulseHome = true;
      } else {
        _pulseAway = true;
      }
    });

    Future.delayed(const Duration(milliseconds: 750), () {
      if (!mounted) return;
      setState(() {
        _pulseHome = false;
        _pulseAway = false;
      });
    });
  }

  Future<void> _incrementMetric(String metric, bool isTeamA) async {
    if (!isHost || _ended || _halfState == 'notStarted') return;

    final field = isTeamA ? 'metricsHome.$metric' : 'metricsAway.$metric';

    try {
      await _fixtureRef.update({field: FieldValue.increment(1)});
      if (!mounted) return;
      setState(() {
        if (isTeamA) {
          _homeMetrics[metric] = (_homeMetrics[metric] ?? 0) + 1;
        } else {
          _awayMetrics[metric] = (_awayMetrics[metric] ?? 0) + 1;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update $metric: $e')),
      );
    }
  }

  void _autoAdvanceIfNeeded() {
    if (!isHost || _busyTransition || _latestData.isEmpty) return;

    final status = _latestData['matchStatus'] as String? ?? 'notStarted';
    final firstMin = _toInt(_latestData['firstHalfDuration']);
    final secondMin = _toInt(_latestData['secondHalfDuration']);
    final phaseTs = _latestData['phaseStart'] as Timestamp?;
    final phaseStart = phaseTs?.toDate();
    final persisted = _toInt(_latestData['elapsedSeconds']);
    if (phaseStart == null) return;
    if (!_isRunning(status)) return;

    final added = DateTime.now().difference(phaseStart).inSeconds;
    final currentElapsed = persisted + added;

    final firstTarget = firstMin * 60;
    final totalTarget = (firstMin + secondMin) * 60;

    if (status == 'firstHalf' && currentElapsed >= firstTarget) {
      _busyTransition = true;
      _fixtureRef.update({
        'matchStatus': 'halfTime',
        'elapsedSeconds': firstTarget,
        'phaseStart': FieldValue.delete(),
      }).whenComplete(() {
        _busyTransition = false;
      });
    } else if (status == 'secondHalf' && currentElapsed >= totalTarget) {
      _busyTransition = true;
      _fixtureRef.update({
        'matchStatus': 'fullTime',
        'elapsedSeconds': totalTarget,
        'phaseStart': FieldValue.delete(),
      }).whenComplete(() async {
        _busyTransition = false;
        await _applyFinalResultToPointsTable();
      });
    } else if (status == 'extra1Running' &&
        currentElapsed >= Duration(minutes: firstMin + secondMin + _extraFirstMin).inSeconds) {
      _busyTransition = true;
      _fixtureRef.update({
        'matchStatus': 'extra1Done',
        'elapsedSeconds': currentElapsed,
        'phaseStart': FieldValue.delete(),
      }).whenComplete(() {
        _busyTransition = false;
      });
    } else if (status == 'extra2Running' &&
        currentElapsed >= Duration(minutes: firstMin + secondMin + _extraFirstMin + _extraSecondMin).inSeconds) {
      _busyTransition = true;
      _fixtureRef.update({
        'matchStatus': 'fullTime',
        'elapsedSeconds': currentElapsed,
        'phaseStart': FieldValue.delete(),
      }).whenComplete(() async {
        _busyTransition = false;
        await _applyFinalResultToPointsTable();
      });
    }
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.montserrat(color: Colors.white70),
      filled: true,
      fillColor: const Color(0xFF0F1A2A),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: _accent, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }
}

enum _GoalType { normal, penalty, ownGoal }

class _TeamPlayerChoice {
  final int index;
  final String name;

  _TeamPlayerChoice({
    required this.index,
    required this.name,
  });
}
