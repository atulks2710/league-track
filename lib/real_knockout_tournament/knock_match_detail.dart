import 'dart:async';
import 'dart:math';
import 'dart:ui';
import 'package:appdemo/real_knockout_tournament/knockPlayercustomizescreen.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

const Color _overlayAccent = Color(0xFF00E5FF);
const Color _overlayGold = Color(0xFFFFD54F);
const Color _overlayViolet = Color(0xFF7C4DFF);
const Color _overlaySoftBlue = Color(0xFF4DD0E1);

enum _GoalType { normal, penalty, ownGoal }

class MatchDetailScreen extends StatefulWidget {
  final String tournamentId;
  final String matchId;
  final Map<String, bool> matchMetrics;
  final bool isHost;

  const MatchDetailScreen({
    super.key,
    required this.tournamentId,
    required this.matchId,
    required this.matchMetrics,
    required this.isHost,
  });

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  final _formKey = GlobalKey<FormState>();
  
  late final DocumentReference<Map<String, dynamic>> _matchRef;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _matchSub;

  final _scoreA = TextEditingController();
  final _scoreB = TextEditingController();
  final _penaltyAController = TextEditingController();
  final _penaltyBController = TextEditingController();

  final AudioPlayer _whistlePlayer = AudioPlayer();
  final AudioPlayer _crowdPlayer = AudioPlayer();

  String _teamA = '';
  String _teamB = '';
  String? _winnerTeam;
  String? _manOfTheMatch;

  int? _penaltyA;
  int? _penaltyB;
  int _firstHalfMin = 0;
  int _secondHalfMin = 0;
  int _extraFirstMin = 0;
  int _extraSecondMin = 0;

  String _halfState = 'notStarted';
  bool _ended = false;
  bool _saving = false;
  bool _loadingDoc = true;
  bool _voiceEnabled = true;

  Duration _elapsed = Duration.zero;
  Duration _baseElapsed = Duration.zero;
  Timer? _ticker;

  List<Map<String, dynamic>> _goalEvents = [];
  Map<String, int> _metrics = {};

  bool _pulseA = false;
  bool _pulseB = false;
  OverlayEntry? _goalOverlayEntry;
  OverlayEntry? _matchEndOverlayEntry;
  bool _overlayVisible = false;
  bool _transitioningHalf = false;
  int _detailTabIndex = 0;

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

    _matchRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('knockoutMatches')
        .doc(widget.matchId);

    _matchSub = _matchRef.snapshots().listen(_onMatchUpdate);
  }

  @override
  void dispose() {
    _goalOverlayEntry?.remove();
    _matchEndOverlayEntry?.remove();
    _matchSub?.cancel();
    _ticker?.cancel();
    _whistlePlayer.dispose();
    _crowdPlayer.dispose();
    _scoreA.dispose();
    _scoreB.dispose();
    _penaltyAController.dispose();
    _penaltyBController.dispose();
    super.dispose();
  }

  InputDecoration _dialogInput(String label) {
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

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _phaseLabel() {
    if (_ended) return 'FULL TIME';
    if (_penaltyA != null && _penaltyB != null) return 'PENALTIES';
    switch (_halfState) {
      case 'notStarted':
        return 'MATCH';
      case 'firstRunning':
        return '1ST HALF';
      case 'firstDone':
        return 'HALF TIME';
      case 'secondRunning':
        return '2ND HALF';
      case 'secondDone':
        return 'FULL TIME';
      case 'extra1Running':
        return 'ET 1';
      case 'extra1Done':
        return 'ET BREAK';
      case 'extra2Running':
        return 'ET 2';
      case 'extra2Done':
        return 'ET DONE';
      case 'penaltiesDone':
        return 'PENALTIES';
      default:
        return 'MATCH';
    }
  }

  String _statusText() {
    if (_ended) return 'FULL TIME';
    if (_penaltyA != null && _penaltyB != null) return 'PENALTIES';
    if (_halfState.contains('Running')) return 'LIVE';
    if (_halfState == 'firstDone') return 'HALF TIME';
    if (_halfState == 'secondDone') return 'FULL TIME';
    if (_halfState == 'extra1Done') return 'ET BREAK';
    if (_halfState == 'extra2Done') return 'ET DONE';
    return 'MATCH';
  }

  String _statusColorKey() {
    if (_ended) return 'gold';
    if (_penaltyA != null && _penaltyB != null) return 'violet';
    if (_halfState.contains('Running')) return 'danger';
    return 'accent';
  }

  Color _statusColor() {
    switch (_statusColorKey()) {
      case 'gold':
        return _gold;
      case 'violet':
        return _violet;
      case 'danger':
        return _danger;
      default:
        return _accent;
    }
  }

  Future<void> _playAsset(AudioPlayer player, String asset) async {
    try {
      await player.stop();
      await player.play(AssetSource(asset));
    } catch (_) {
      // Optional effect only.
    }
  }

  Future<void> _playGoalCelebrationSounds({
    required bool penalty,
    required bool ownGoal,
  }) async {
    HapticFeedback.mediumImpact();

    try {
      if (penalty) {
        await _playAsset(_whistlePlayer, 'sounds/whistle.mp3');
        await Future<void>.delayed(const Duration(milliseconds: 180));
        await _playAsset(_crowdPlayer, 'sounds/crowd_cheer.mp3');
      } else if (ownGoal) {
        await _playAsset(_whistlePlayer, 'sounds/whistle.mp3');
        await Future<void>.delayed(const Duration(milliseconds: 180));
        await _playAsset(_crowdPlayer, 'sounds/crowd_reaction.mp3');
      } else {
        await _playAsset(_whistlePlayer, 'sounds/goal_whistle.mp3');
        await Future<void>.delayed(const Duration(milliseconds: 180));
        await _playAsset(_crowdPlayer, 'sounds/stadium_cheer.mp3');
      }
    } catch (_) {
      // Keep UI safe even if audio fails.
    }
  }

  void _announceGoal({
    required String title,
    required String scorer,
    required String team,
    required int minute,
    required bool penalty,
    required bool ownGoal,
  }) {
    if (!_voiceEnabled) return;

    try {
      final text = ownGoal
          ? 'Own goal by $scorer. Goal awarded to $team at $minute minutes.'
          : penalty
              ? 'Penalty goal for $team. $scorer scores at $minute minutes.'
              : 'Goal for $team. $scorer scores at $minute minutes.';
      SemanticsService.announce(text, Directionality.of(context));
    } catch (_) {
      debugPrint('$title: $scorer for $team at $minute');
    }
  }

  void _showGoalOverlay(Map<String, dynamic> event) {
    if (!mounted) return;

    _goalOverlayEntry?.remove();
    _goalOverlayEntry = null;

    final overlay = Overlay.of(context, rootOverlay: true);
    if (overlay == null) return;

    _overlayVisible = true;

    _goalOverlayEntry = OverlayEntry(
      builder: (_) {
        return _GoalCelebrationOverlay(
          event: event,
          scoreA: int.tryParse(_scoreA.text) ?? 0,
          scoreB: int.tryParse(_scoreB.text) ?? 0,
          teamA: _teamA,
          teamB: _teamB,
          elapsed: _fmt(_elapsed),
          onDismissed: () {
            if (_overlayVisible) {
              _overlayVisible = false;
              _goalOverlayEntry?.remove();
              _goalOverlayEntry = null;
            }
          },
        );
      },
    );

    overlay.insert(_goalOverlayEntry!);
  }

  void _pulseScore(bool isTeamA) {
    if (!mounted) return;

    setState(() {
      _pulseA = isTeamA;
      _pulseB = !isTeamA;
    });

    Future.delayed(const Duration(milliseconds: 750), () {
      if (!mounted) return;
      setState(() {
        _pulseA = false;
        _pulseB = false;
      });
    });
  }

  Future<void> _startMatch() async {
    if (_ended || _halfState != 'notStarted') return;

    final firstCtrl = TextEditingController();
    final secondCtrl = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Set Half Durations',
            style: GoogleFonts.montserrat(
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: firstCtrl,
                style: GoogleFonts.montserrat(color: Colors.white),
                decoration: _dialogInput('First half (min)'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: secondCtrl,
                style: GoogleFonts.montserrat(color: Colors.white),
                decoration: _dialogInput('Second half (min)'),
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
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              child: const Text('Start'),
            ),
          ],
        ),
      );
      if (ok != true) return;

      final ff = int.tryParse(firstCtrl.text.trim()) ?? 0;
      final ss = int.tryParse(secondCtrl.text.trim()) ?? 0;
      if (ff <= 0 || ss <= 0) return;

      await _matchRef.update({
        'firstHalfMin': ff,
        'secondHalfMin': ss,
        'halfState': 'firstRunning',
        'timerStart': FieldValue.serverTimestamp(),
      });
    } finally {
      firstCtrl.dispose();
      secondCtrl.dispose();
    }
  }

  Future<void> _startSecondHalf() async {
    if (_ended || _halfState != 'firstDone') return;
    await _matchRef.update({
      'halfState': 'secondRunning',
      'timerStart': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _startExtraTime() async {
    if (_ended || _halfState != 'secondDone') return;
    if ((int.tryParse(_scoreA.text) ?? 0) != (int.tryParse(_scoreB.text) ?? 0)) return;

    final firstCtr = TextEditingController();
    final secondCtr = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Set Extra Time Durations',
            style: GoogleFonts.montserrat(
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: firstCtr,
                style: GoogleFonts.montserrat(color: Colors.white),
                decoration: _dialogInput('ET First half (min)'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: secondCtr,
                style: GoogleFonts.montserrat(color: Colors.white),
                decoration: _dialogInput('ET Second half (min)'),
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
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              child: const Text('Start ET'),
            ),
          ],
        ),
      );
      if (ok != true) return;

      final ef = int.tryParse(firstCtr.text.trim()) ?? 0;
      final es = int.tryParse(secondCtr.text.trim()) ?? 0;
      if (ef <= 0 || es <= 0) return;

      await _matchRef.update({
        'extraFirstMin': ef,
        'extraSecondMin': es,
        'halfState': 'extra1Running',
        'timerStart': FieldValue.serverTimestamp(),
      });
    } finally {
      firstCtr.dispose();
      secondCtr.dispose();
    }
  }

  Future<void> _startExtraSecondHalf() async {
    if (_ended || _halfState != 'extra1Done') return;
    await _matchRef.update({
      'halfState': 'extra2Running',
      'timerStart': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _endMatch() async {
    if (_ended) return;

    if (_halfState.contains('Running')) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stop the half before ending the match')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'End Match',
          style: GoogleFonts.montserrat(
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        content: Text(
          'No further edits will be allowed.',
          style: GoogleFonts.montserrat(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('End Match'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final scoreA = int.tryParse(_scoreA.text) ?? 0;
    final scoreB = int.tryParse(_scoreB.text) ?? 0;
    String? winner;

    if (_penaltyA != null && _penaltyB != null) {
      if (_penaltyA! > _penaltyB!) {
        winner = _teamA;
      } else if (_penaltyB! > _penaltyA!) {
        winner = _teamB;
      }
    } else if (scoreA > scoreB) {
      winner = _teamA;
    } else if (scoreB > scoreA) {
      winner = _teamB;
    }

    await _matchRef.update({
      'isEnded': true,
      'ended': true,
      if (winner != null) 'winner': winner,
    });

    _showMatchEndOverlay(winner ?? 'FULL TIME');
  }

  void _showMatchEndOverlay(String winnerText) {
    if (!mounted) return;

    _matchEndOverlayEntry?.remove();
    _matchEndOverlayEntry = null;

    final overlay = Overlay.of(context, rootOverlay: true);
    if (overlay == null) return;

    _matchEndOverlayEntry = OverlayEntry(
      builder: (_) => _MatchEndOverlay(
        winnerText: winnerText,
        teamA: _teamA,
        teamB: _teamB,
        scoreA: int.tryParse(_scoreA.text) ?? 0,
        scoreB: int.tryParse(_scoreB.text) ?? 0,
        penA: _penaltyA,
        penB: _penaltyB,
        onDismissed: () {
          _matchEndOverlayEntry?.remove();
          _matchEndOverlayEntry = null;
        },
      ),
    );

    overlay.insert(_matchEndOverlayEntry!);
  }

  void _onMatchUpdate(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) {
      if (mounted) {
        setState(() {
          _loadingDoc = false;
        });
      }
      return;
    }

    final d = snap.data() ?? {};

    if (!mounted) return;
    setState(() {
      _loadingDoc = false;

      _teamA = (d['teamA'] ?? '').toString();
      _teamB = (d['teamB'] ?? '').toString();
      _winnerTeam = (d['winner'] ?? '').toString().trim().isEmpty ? null : d['winner'].toString();
      _manOfTheMatch =
          (d['manOfTheMatch'] ?? '').toString().trim().isEmpty ? null : d['manOfTheMatch'].toString();

      _ended = d['isEnded'] as bool? ?? d['ended'] as bool? ?? false;
      _firstHalfMin = d['firstHalfMin'] as int? ?? 0;
      _secondHalfMin = d['secondHalfMin'] as int? ?? 0;
      _extraFirstMin = d['extraFirstMin'] as int? ?? 0;
      _extraSecondMin = d['extraSecondMin'] as int? ?? 0;
      _halfState = d['halfState'] as String? ?? 'notStarted';

      _penaltyA = d['penaltyA'] as int?;
      _penaltyB = d['penaltyB'] as int?;

      _scoreA.text = (d['scoreA'] ?? 0).toString();
      _scoreB.text = (d['scoreB'] ?? 0).toString();

      final metricsRaw = (d['metrics'] as Map<String, dynamic>?) ?? {};
      _metrics = {};
      metricsRaw.forEach((key, value) {
        final v = value is int ? value : int.tryParse(value.toString()) ?? 0;
        _metrics[key] = v;
      });

      final rawEvents = (d['goalEvents'] as List<dynamic>?) ?? [];
      _goalEvents = rawEvents.where((e) => e is Map).map((e) => Map<String, dynamic>.from(e as Map)).toList()
        ..sort((a, b) {
          final ta = int.tryParse(a['minute'].toString()) ?? 0;
          final tb = int.tryParse(b['minute'].toString()) ?? 0;
          return ta.compareTo(tb);
        });

      final ts = d['timerStart'] as Timestamp?;
      if (!_ended && ts != null && _halfState.contains('Running')) {
        switch (_halfState) {
          case 'secondRunning':
            _baseElapsed = Duration(minutes: _firstHalfMin);
            break;
          case 'extra1Running':
            _baseElapsed = Duration(minutes: _firstHalfMin + _secondHalfMin);
            break;
          case 'extra2Running':
            _baseElapsed = Duration(minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin);
            break;
          default:
            _baseElapsed = Duration.zero;
        }
        _startTicker(ts.toDate());
      } else {
        _ticker?.cancel();
        if (_halfState == 'firstDone') {
          _elapsed = Duration(minutes: _firstHalfMin);
        } else if (_halfState == 'secondDone') {
          _elapsed = Duration(minutes: _firstHalfMin + _secondHalfMin);
        } else if (_halfState == 'extra1Done') {
          _elapsed = Duration(minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin);
        } else if (_halfState == 'extra2Done') {
          _elapsed = Duration(minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin + _extraSecondMin);
        }
      }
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
      final tot = _baseElapsed + diff;
      setState(() => _elapsed = tot);

      if (_transitioningHalf) return;

      if (_halfState == 'firstRunning' && tot >= Duration(minutes: _firstHalfMin)) {
        _transitioningHalf = true;
        t.cancel();
        _matchRef.update({'halfState': 'firstDone'}).whenComplete(() {
          _transitioningHalf = false;
        });
      } else if (_halfState == 'secondRunning' &&
          tot >= Duration(minutes: _firstHalfMin + _secondHalfMin)) {
        _transitioningHalf = true;
        t.cancel();
        _matchRef.update({'halfState': 'secondDone'}).whenComplete(() {
          _transitioningHalf = false;
        });
      } else if (_halfState == 'extra1Running' &&
          tot >= Duration(minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin)) {
        _transitioningHalf = true;
        t.cancel();
        _matchRef.update({'halfState': 'extra1Done'}).whenComplete(() {
          _transitioningHalf = false;
        });
      } else if (_halfState == 'extra2Running' &&
          tot >= Duration(minutes: _firstHalfMin + _secondHalfMin + _extraFirstMin + _extraSecondMin)) {
        _transitioningHalf = true;
        t.cancel();
        _matchRef.update({'halfState': 'extra2Done'}).whenComplete(() {
          _transitioningHalf = false;
        });
      }
    });
  }

  Future<Map<String, List<String>>> _loadPlayers() async {
    final snap = await FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('joinedTeams')
        .get();

    final result = <String, List<String>>{};

    for (final doc in snap.docs) {
      final data = doc.data();
      final teamName = (data['teamName'] ?? '').toString().trim();
      final rawPlayers = data['players'] as List<dynamic>? ?? [];
      final players = <String>[];

      for (final item in rawPlayers) {
        if (item is Map<String, dynamic>) {
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty) players.add(name);
        } else if (item is Map) {
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty) players.add(name);
        }
      }

      if (teamName.isNotEmpty) {
        result[teamName] = players;
      }
    }

    return result;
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
    required List<String> players,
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
                items: players
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(
                          p,
                          style: GoogleFonts.montserrat(color: Colors.white),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setLocal(() => selected = value),
                decoration: _dialogInput('Choose player'),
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

  Future<void> _handleGoalTap({
    required bool isTeamA,
    required String teamA,
    required String teamB,
  }) async {
    if (!widget.isHost || _ended || _halfState == 'notStarted' || _halfState == 'penaltiesDone') return;

    final goalType = await _chooseGoalType();
    if (goalType == null) return;

    final rosters = await _loadPlayers();
    final scoringTeam = isTeamA ? teamA : teamB;
    final opponentTeam = isTeamA ? teamB : teamA;

    final scoringPlayers = rosters[scoringTeam] ?? const <String>[];
    final opponentPlayers = rosters[opponentTeam] ?? const <String>[];

    String? scorer;
    bool penalty = false;
    bool ownGoal = false;

    if (goalType == _GoalType.ownGoal) {
      scorer = await _pickPlayerDialog(
        title: 'Select Own Goal Player',
        players: opponentPlayers,
      );
      if (scorer == null || scorer.isEmpty) return;
      ownGoal = true;
    } else if (goalType == _GoalType.penalty) {
      scorer = await _pickPlayerDialog(
        title: 'Select Penalty Scorer',
        players: scoringPlayers,
      );
      if (scorer == null || scorer.isEmpty) return;
      penalty = true;
    } else {
      scorer = await _pickPlayerDialog(
        title: 'Select Goal Scorer',
        players: scoringPlayers,
      );
      if (scorer == null || scorer.isEmpty) return;
    }

    await _registerGoal(
      scoringTeam: scoringTeam,
      scorer: scorer,
      assist: null,
      penalty: penalty,
      ownGoal: ownGoal,
      note: null,
    );
  }

  String _goalLineText(Map<String, dynamic> event) {
    final minute = (event['minute'] ?? 0).toString();
    final scorer = (event['scorer'] ?? '').toString().trim();
    final penalty = event['penalty'] == true;
    final ownGoal = event['ownGoal'] == true;

    final suffix = penalty
        ? ' (p)'
        : ownGoal
            ? ' (OG)'
            : '';

    return "$minute'$scorer$suffix";
  }

  Color _goalLineColor(Map<String, dynamic> event, bool isLeftTeam) {
    if (event['ownGoal'] == true) return _danger;
    if (event['penalty'] == true) return _gold;
    return _softBlue;
  }

  Future<void> _registerGoal({
    required String scoringTeam,
    required String scorer,
    required String? assist,
    required bool penalty,
    required bool ownGoal,
    required String? note,
  }) async {
    if (_ended) return;

    final isTeamA = scoringTeam == _teamA;
    final minute = _elapsed.inMinutes + 1;

    final event = <String, dynamic>{
      'team': scoringTeam,
      'scorer': scorer,
      'minute': minute,
      'time': "$minute'",
      'penalty': penalty,
      'ownGoal': ownGoal,
      'note': note,
      if (assist != null && assist.trim().isNotEmpty) 'assist': assist.trim(),
    };

    final updates = <String, dynamic>{
      isTeamA ? 'scoreA' : 'scoreB': FieldValue.increment(1),
      'goalEvents': FieldValue.arrayUnion([event]),
    };

    await _matchRef.update(updates);

    if (!mounted) return;

    _pulseScore(isTeamA);

    if (_voiceEnabled) {
      await _playGoalCelebrationSounds(penalty: penalty, ownGoal: ownGoal);
      _announceGoal(
        title: ownGoal ? 'Own goal' : penalty ? 'Penalty goal' : 'Goal',
        scorer: scorer,
        team: scoringTeam,
        minute: minute,
        penalty: penalty,
        ownGoal: ownGoal,
      );
    }

    _showGoalOverlay(event);
  }

  Future<void> _incrementMetric(String metric, bool isTeamA) async {
    if (!widget.isHost || _ended || _halfState == 'notStarted' || _halfState == 'penaltiesDone') return;

    final key = '${metric}${isTeamA ? 'A' : 'B'}';
    final current = _metrics[key] ?? 0;
    final next = current + 1;

    setState(() {
      _metrics[key] = next;
    });

    await _matchRef.update({
      'metrics.$key': FieldValue.increment(1),
    });
  }

  Future<void> _showManOfTheMatchDialog({
    required String tournamentId,
    required String teamA,
    required String teamB,
    required String matchId,
  }) async {
    final rosters = await _loadPlayers();
    final players = <String>{
      ...(rosters[teamA] ?? const <String>[]),
      ...(rosters[teamB] ?? const <String>[]),
    }.toList()
      ..sort();

    if (players.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No players found for MOTM selection')),
      );
      return;
    }

    String? selectedPlayer;

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Select Man of the Match',
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: StatefulBuilder(
            builder: (context, setLocal) {
              return DropdownButtonFormField<String>(
                value: selectedPlayer,
                items: players
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(
                          p,
                          style: GoogleFonts.montserrat(color: Colors.white),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setLocal(() => selectedPlayer = value),
                decoration: _dialogInput('Choose Player'),
                dropdownColor: _card,
                style: GoogleFonts.montserrat(color: Colors.white),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (selectedPlayer != null) {
                  _saveManOfTheMatch(
                    tournamentId: tournamentId,
                    matchId: matchId,
                    playerName: selectedPlayer!,
                  );
                  Navigator.of(ctx).pop();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveManOfTheMatch({
    required String tournamentId,
    required String matchId,
    required String playerName,
  }) async {
    final matchRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(tournamentId)
        .collection('knockoutMatches')
        .doc(matchId);

    await matchRef.set(
      {'manOfTheMatch': playerName},
      SetOptions(merge: true),
    );
  }

  Future<void> _askPenalties({required String teamA, required String teamB}) async {
    if (_halfState != 'secondDone' && _halfState != 'extra2Done') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Penalties can be entered only after extra time or full time')),
      );
      return;
    }

    _penaltyAController.text = '';
    _penaltyBController.text = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            final a = int.tryParse(_penaltyAController.text.trim()) ?? 0;
            final b = int.tryParse(_penaltyBController.text.trim()) ?? 0;
            return AlertDialog(
              backgroundColor: _card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: Text(
                'Penalty Shoot-out',
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Live shootout tracker',
                    style: GoogleFonts.montserrat(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _penaltyDotsRow(
                    int.tryParse(_penaltyAController.text.trim()) ?? 0,
                    int.tryParse(_penaltyBController.text.trim()) ?? 0,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _penaltyAController,
                    onChanged: (_) => setLocal(() {}),
                    style: GoogleFonts.montserrat(color: Colors.white),
                    decoration: _dialogInput('$teamA Penalties'),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _penaltyBController,
                    onChanged: (_) => setLocal(() {}),
                    style: GoogleFonts.montserrat(color: Colors.white),
                    decoration: _dialogInput('$teamB Penalties'),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _statusBadge(
                          label: '$teamA  ${a.clamp(0, 5)}',
                          color: _gold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _statusBadge(
                          label: '$teamB  ${b.clamp(0, 5)}',
                          color: _softBlue,
                        ),
                      ),
                    ],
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
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true) return;

    final pA = int.tryParse(_penaltyAController.text.trim()) ?? 0;
    final pB = int.tryParse(_penaltyBController.text.trim()) ?? 0;

    if (!mounted) return;
    setState(() {
      _penaltyA = pA;
      _penaltyB = pB;
      _halfState = 'penaltiesDone';
    });

    String? winner;
    if (pA > pB) {
      winner = teamA;
    } else if (pB > pA) {
      winner = teamB;
    }

    await _matchRef.update({
      'penaltyA': pA,
      'penaltyB': pB,
      'halfState': 'penaltiesDone',
      if (winner != null) 'winner': winner,
    });
  }

  Future<void> _saveStats() async {
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;

    setState(() => _saving = true);

    try {
      await _matchRef.update({
        'scoreA': int.tryParse(_scoreA.text) ?? 0,
        'scoreB': int.tryParse(_scoreB.text) ?? 0,
        'metrics': _metrics,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stats saved')),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _statusBadge({required String label, required Color color, bool glow = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.22)),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: color.withOpacity(0.20),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Text(
        label,
        style: GoogleFonts.montserrat(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _roundAddButton({required VoidCallback onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 34,
          height: 34,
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

  Widget _smallScoreBubble(
    int score, {
    required bool active,
    required bool pulse,
  }) {
    return AnimatedScale(
      scale: pulse ? 1.16 : (active ? 1.05 : 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 54,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pulse
              ? Colors.white.withOpacity(0.14)
              : active
                  ? Colors.white.withOpacity(0.10)
                  : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: pulse ? _gold.withOpacity(0.55) : Colors.white.withOpacity(0.08),
            width: pulse ? 1.6 : 1.0,
          ),
          boxShadow: pulse
              ? [
                  BoxShadow(
                    color: _gold.withOpacity(0.45),
                    blurRadius: 22,
                    spreadRadius: 1.2,
                  ),
                ]
              : null,
        ),
        child: Text(
          '$score',
          style: GoogleFonts.bebasNeue(
            fontSize: 28,
            color: Colors.white,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }

  Widget _penaltyDotsRow(int a, int b) {
    const total = 5;
    final aCount = a.clamp(0, total);
    final bCount = b.clamp(0, total);

    Widget rowDots(int count, Color color) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          total,
          (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Icon(
              i < count ? Icons.circle : Icons.circle_outlined,
              size: 8,
              color: i < count ? color : Colors.white38,
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        rowDots(aCount, _gold),
        const SizedBox(height: 4),
        rowDots(bCount, _softBlue),
      ],
    );
  }

  Widget _teamPanel({
    required String team,
    required int score,
    required bool isLeft,
    required bool showHostActions,
    required VoidCallback? onPlus,
    required List<Map<String, dynamic>> teamEvents,
    required bool pulse,
  }) {
    return Column(
      crossAxisAlignment: isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(
          team,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: isLeft ? TextAlign.left : TextAlign.right,
          style: GoogleFonts.bebasNeue(
            color: Colors.white,
            fontSize: 30,
            height: 0.95,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: isLeft ? MainAxisAlignment.start : MainAxisAlignment.end,
          children: [
            if (showHostActions && isLeft) _roundAddButton(onTap: onPlus!),
            if (showHostActions && isLeft) const SizedBox(width: 8),
            _smallScoreBubble(score, active: showHostActions, pulse: pulse),
            if (showHostActions && !isLeft) const SizedBox(width: 8),
            if (showHostActions && !isLeft) _roundAddButton(onTap: onPlus!),
          ],
        ),
        const SizedBox(height: 10),
        if (teamEvents.isEmpty)
          Text(
            'No goals yet',
            textAlign: isLeft ? TextAlign.left : TextAlign.right,
            style: GoogleFonts.montserrat(
              color: Colors.white54,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          )
        else
          ...teamEvents.map(
            (event) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                _goalLineText(event),
                textAlign: isLeft ? TextAlign.left : TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.montserrat(
                  fontSize: 11.4,
                  color: _goalLineColor(event, isLeft),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _scoreboardCard(String teamA, String teamB, bool showHostActions) {
    final scoreA = int.tryParse(_scoreA.text) ?? 0;
    final scoreB = int.tryParse(_scoreB.text) ?? 0;
    final live = _halfState.contains('Running');
    final grouped = <String, List<Map<String, dynamic>>>{teamA: [], teamB: []};
    for (final event in _goalEvents) {
      final team = (event['team'] ?? '').toString();
      grouped.putIfAbsent(team, () => []).add(event);
    }
    for (final e in grouped.entries) {
      e.value.sort((a, b) {
        final ma = int.tryParse(a['minute'].toString()) ?? 0;
        final mb = int.tryParse(b['minute'].toString()) ?? 0;
        return ma.compareTo(mb);
      });
    }

    final penaltyText = (_penaltyA != null && _penaltyB != null) ? 'Pen $_penaltyA - $_penaltyB' : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C),
            live ? const Color(0xFF1A1F35) : const Color(0xFF0B1624),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: live ? _danger.withOpacity(0.18) : _accent.withOpacity(0.10),
            blurRadius: 30,
            spreadRadius: 1.5,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _statusBadge(
                label: live ? 'LIVE' : _ended ? 'FULL TIME' : 'MATCH',
                color: live ? _danger : _accent,
                glow: live,
              ),
              const SizedBox(width: 8),
              _statusBadge(
                label: _phaseLabel(),
                color: _phaseLabel() == 'PENALTIES' ? _violet : _gold,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _teamPanel(
                  team: teamA,
                  score: scoreA,
                  isLeft: true,
                  showHostActions: showHostActions,
                  onPlus: showHostActions ? () => _handleGoalTap(isTeamA: true, teamA: teamA, teamB: teamB) : null,
                  teamEvents: grouped[teamA] ?? const <Map<String, dynamic>>[],
                  pulse: _pulseA,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: live ? 1.03 : 1.0,
                    duration: const Duration(milliseconds: 220),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _fmt(_elapsed),
                        style: GoogleFonts.montserrat(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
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
                  if (penaltyText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      penaltyText,
                      style: GoogleFonts.montserrat(
                        color: _overlayViolet,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _penaltyDotsRow(_penaltyA ?? 0, _penaltyB ?? 0),
                  ],
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _teamPanel(
                  team: teamB,
                  score: scoreB,
                  isLeft: false,
                  showHostActions: showHostActions,
                  onPlus: showHostActions ? () => _handleGoalTap(isTeamA: false, teamA: teamA, teamB: teamB) : null,
                  teamEvents: grouped[teamB] ?? const <Map<String, dynamic>>[],
                  pulse: _pulseB,
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 280.ms).slideY(begin: 0.06, end: 0, duration: 280.ms);
  }

  Widget _miniMetricRow(
    String metric, {
    required bool showHostActions,
    required String teamA,
    required String teamB,
  }) {
    final aKey = '${metric}A';
    final bKey = '${metric}B';
    final aVal = _metrics[aKey] ?? 0;
    final bVal = _metrics[bKey] ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(
        children: [
          if (showHostActions) _roundAddButton(onTap: () => _incrementMetric(metric, true)),
          if (showHostActions) const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teamA,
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
                  teamB,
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
          if (showHostActions) const SizedBox(width: 10),
          if (showHostActions) _roundAddButton(onTap: () => _incrementMetric(metric, false)),
        ],
      ),
    ).animate().fadeIn(duration: 220.ms).slideX(begin: 0.05, end: 0, duration: 220.ms);
  }

  Widget _metricsCard(String teamA, String teamB, bool showHostActions) {
    final metrics = widget.matchMetrics.entries.where((e) => e.value).map((e) => e.key).toList();
    if (metrics.isEmpty) return const SizedBox.shrink();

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
                      showHostActions ? 'Host controls enabled' : 'View only',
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
          for (final metric in metrics)
            _miniMetricRow(
              metric,
              showHostActions: showHostActions,
              teamA: teamA,
              teamB: teamB,
            ),
        ],
      ),
    ).animate().fadeIn(duration: 260.ms).slideY(begin: 0.05, end: 0, duration: 260.ms);
  }

  Widget _motmCard() {
    if (_manOfTheMatch == null || _manOfTheMatch!.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return _sectionCard(
      title: 'Man of the Match',
      subtitle: 'Selected highlight player',
      icon: Icons.star_rounded,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: [
              _gold.withOpacity(0.18),
              Colors.white.withOpacity(0.05),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: _gold.withOpacity(0.22)),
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
              child: const Icon(Icons.emoji_events, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _manOfTheMatch!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.bebasNeue(
                  color: Colors.white,
                  fontSize: 30,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 240.ms).slideX(begin: 0.05, end: 0, duration: 240.ms);
  }

  Widget _winnerCard() {
    if (_winnerTeam == null || _winnerTeam!.trim().isEmpty) return const SizedBox.shrink();

    return _sectionCard(
      title: 'Winner',
      subtitle: 'Tournament progression result',
      icon: Icons.emoji_events_outlined,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: _success.withOpacity(0.10),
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
              child: Text(
                _winnerTeam!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.bebasNeue(
                  color: Colors.white,
                  fontSize: 30,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 240.ms).slideX(begin: 0.05, end: 0, duration: 240.ms);
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required Widget child,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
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
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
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
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _accent.withOpacity(0.30),
                      _accent.withOpacity(0.10),
                    ],
                  ),
                  border: Border.all(color: _accent.withOpacity(0.18)),
                ),
                child: Icon(icon, color: _accent, size: 20),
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
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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
          const SizedBox(height: 16),
          child,
        ],
      ),
    ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.04, end: 0, duration: 250.ms);
  }

  Widget _eventDetailsCard() {
    return _sectionCard(
      title: 'Match Summary',
      subtitle: 'Quick live information',
      icon: Icons.info_outline_rounded,
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _infoChip(
            label: 'Status',
            icon: Icons.flag_outlined,
            color: _statusColor(),
            value: _statusText(),
          ),
          _infoChip(
            label: 'Timer',
            icon: Icons.timer_outlined,
            color: _gold,
            value: _ended ? 'Full Time' : _fmt(_elapsed),
          ),
          if (_penaltyA != null && _penaltyB != null)
            _infoChip(
              label: 'Pen',
              icon: Icons.sports_soccer,
              color: _violet,
              value: '$_penaltyA - $_penaltyB',
            ),
        ],
      ),
    );
  }

  Widget _infoChip({
    required String label,
    required IconData icon,
    required Color color,
    required String value,
  }) {
    return Container(
      constraints: const BoxConstraints(minWidth: 105),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 15),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.montserrat(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
Widget _detailTabBar() {
  return Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.04),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withOpacity(0.06)),
    ),
    child: Row(
      children: [
        _detailTabChip(label: 'STATS', index: 0),
        const SizedBox(width: 8),
        _detailTabChip(label: 'PLAYERS', index: 1),
      ],
    ),
  );
}

Widget _detailTabChip({
  required String label,
  required int index,
}) {
  final selected = _detailTabIndex == index;

  return Expanded(
    child: GestureDetector(
      onTap: () {
        if (!mounted) return;
        setState(() => _detailTabIndex = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? _accent.withOpacity(0.18) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? _accent.withOpacity(0.35) : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ),
    ),
  );
}
// 4) Replace your detail screen content order so Match Summary is BELOW Metrics
Widget _buildStatsView(String teamA, String teamB, bool showHostActions) {
  return AnimatedSwitcher(
    duration: const Duration(milliseconds: 260),
    child: Column(
      key: const ValueKey('stats_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _metricsCard(teamA, teamB, showHostActions),
        const SizedBox(height: 16),
        _eventDetailsCard(), // now below metrics
        const SizedBox(height: 16),
        if (_manOfTheMatch != null && _manOfTheMatch!.trim().isNotEmpty) ...[
          _motmCard(),
          const SizedBox(height: 16),
        ],
        _winnerCard(),
        const SizedBox(height: 10),
      ],
    ),
  );
}

// 1) Replace your PLAYERS tab body with this
Widget _buildPlayersView() {
  return FutureBuilder<Map<String, List<String>>>(
    future: _loadPlayers(),
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: const Center(child: CircularProgressIndicator()),
        );
      }

      final rosters = snapshot.data!;
      final teamAPlayers = rosters[_teamA] ?? const <String>[];
      final teamBPlayers = rosters[_teamB] ?? const <String>[];

      return Column(
        key: const ValueKey('players_view'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionCard(
            title: 'Customize Teams',
            subtitle: 'Open the player customize page for this match',
            icon: Icons.groups_2_rounded,
            child: Column(
              children: [
                _teamCustomizeCard(
                  teamName: _teamA,
                  players: teamAPlayers,
                ),
                const SizedBox(height: 12),
                _teamCustomizeCard(
                  teamName: _teamB,
                  players: teamBPlayers,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tap a team to open Knock Player Customize.',
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    },
  );
}

// 2) Replace the OPEN action in _teamCustomizeCard with this

  Widget _teamCustomizeCard({
    required String teamName,
    required List<String> players,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _accent.withOpacity(0.16),
                ),
                child: const Icon(Icons.groups_rounded, color: _accent, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      teamName.isEmpty ? 'Team' : teamName,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 24,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      '${players.length} players available',
                      style: GoogleFonts.montserrat(
                        fontSize: 11.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: teamName.isEmpty
                    ? null
                    : () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => KnockPlayerCustomizeScreen(
                              tournamentId: widget.tournamentId,
                              matchId: widget.matchId,
                              teamName: teamName,
                              opponentTeam: teamName == _teamA ? _teamB : _teamA,
                            ),
                          ),
                        );
                      },
                child: const Text('OPEN'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (players.isEmpty)
            Text(
              'No players found for this team.',
              style: GoogleFonts.montserrat(
                color: Colors.white54,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final player in players.take(8))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withOpacity(0.08)),
                    ),
                    child: Text(
                      player,
                      style: GoogleFonts.montserrat(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (players.length > 8)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: _accent.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _accent.withOpacity(0.18)),
                    ),
                    child: Text(
                      '+${players.length - 8} more',
                      style: GoogleFonts.montserrat(
                        color: _accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

// 3) Replace _buildHostControls with this responsive version
Widget _buildHostControls(bool tiedAtFT) {
  if (_ended) return const SizedBox.shrink();

  return SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 420;
          final buttonWidth = isNarrow
              ? constraints.maxWidth
              : (constraints.maxWidth - 20) / 3;

          Widget actionButton({
            required String label,
            required IconData icon,
            required Color background,
            required VoidCallback? onPressed,
          }) {
            return SizedBox(
              width: buttonWidth,
              height: isNarrow ? 48 : 54,
              child: ElevatedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: isNarrow ? 18 : 20),
                label: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: isNarrow ? 11.2 : 12.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  backgroundColor: background,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: Colors.grey,
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            );
          }

          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              actionButton(
                label: _halfState == 'notStarted'
                    ? 'Start Match'
                    : (_halfState == 'secondDone' && tiedAtFT)
                        ? 'Start ET'
                        : 'Start',
                icon: Icons.play_arrow_rounded,
                background: _accent,
                onPressed: widget.isHost &&
                        (_halfState == 'notStarted' ||
                            (_halfState == 'secondDone' && tiedAtFT))
                    ? () {
                        if (_halfState == 'notStarted') {
                          _startMatch();
                        } else {
                          _startExtraTime();
                        }
                      }
                    : null,
              ),
              actionButton(
                label: _halfState == 'firstDone'
                    ? '2nd Half'
                    : (_halfState == 'extra1Done')
                        ? '2nd ET'
                        : 'Next',
                icon: Icons.refresh_rounded,
                background: _success,
                onPressed: widget.isHost &&
                        (_halfState == 'firstDone' || _halfState == 'extra1Done')
                    ? () {
                        if (_halfState == 'firstDone') {
                          _startSecondHalf();
                        } else {
                          _startExtraSecondHalf();
                        }
                      }
                    : null,
              ),
              actionButton(
                label: 'End Match',
                icon: Icons.flag_rounded,
                background: _danger,
                onPressed: _ended ? null : _endMatch,
              ),
            ],
          );
        },
      ),
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    if (_loadingDoc) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final scoreA = int.tryParse(_scoreA.text) ?? 0;
    final scoreB = int.tryParse(_scoreB.text) ?? 0;
    final tiedAtFT = _halfState == 'secondDone' && scoreA == scoreB;
    final showHostActions =
        widget.isHost && !_ended && _halfState != 'notStarted' && _halfState != 'penaltiesDone';

    return Scaffold(
      backgroundColor: _bg,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          '$_teamA vs $_teamB',
          style: GoogleFonts.montserrat(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
        actions: [
          if (widget.isHost)
            IconButton(
              icon: const Icon(Icons.star_rounded, color: Colors.amberAccent),
              tooltip: 'Select Man of the Match',
              onPressed: () => _showManOfTheMatchDialog(
                tournamentId: widget.tournamentId,
                teamA: _teamA,
                teamB: _teamB,
                matchId: widget.matchId,
              ),
            ),
          if (widget.isHost)
            IconButton(
              icon: const Icon(Icons.sports_soccer),
              tooltip: 'Enter Penalties',
              onPressed: () => _askPenalties(teamA: _teamA, teamB: _teamB),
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
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, widget.isHost ? 136 : 16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _scoreboardCard(_teamA, _teamB, showHostActions),
                  const SizedBox(height: 16),
                  _detailTabBar(),
                  const SizedBox(height: 14),
                AnimatedSwitcher(
  duration: const Duration(milliseconds: 240),
  child: _detailTabIndex == 0
      ? _buildStatsView(_teamA, _teamB, widget.isHost)
      : _buildPlayersView(),
),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: widget.isHost ? _buildHostControls(tiedAtFT) : null,
    );
  }
}
class _BottomActionButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final Color background;
  final VoidCallback? onPressed;

  const _BottomActionButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: icon,
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.montserrat(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: background,
          foregroundColor: Colors.black,
          disabledBackgroundColor: Colors.grey,
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
    );
  }
}

class _GoalCelebrationOverlay extends StatefulWidget {
  final Map<String, dynamic> event;
  final int scoreA;
  final int scoreB;
  final String teamA;
  final String teamB;
  final String elapsed;
  final VoidCallback onDismissed;

  const _GoalCelebrationOverlay({
    required this.event,
    required this.scoreA,
    required this.scoreB,
    required this.teamA,
    required this.teamB,
    required this.elapsed,
    required this.onDismissed,
  });

  @override
  State<_GoalCelebrationOverlay> createState() => _GoalCelebrationOverlayState();
}

class _GoalCelebrationOverlayState extends State<_GoalCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Timer _dismissTimer;

  final _rnd = Random();
  final List<_ConfettiDot> _dots = [];

  @override
  void initState() {
    super.initState();

    for (int i = 0; i < 22; i++) {
      _dots.add(
        _ConfettiDot(
          left: _rnd.nextDouble(),
          top: _rnd.nextDouble(),
          size: 6 + _rnd.nextDouble() * 8,
          delay: _rnd.nextDouble(),
        ),
      );
    }

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 220),
    );

    _fade = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _scale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _controller.forward();

    _dismissTimer = Timer(const Duration(milliseconds: 2300), () async {
      if (!mounted) return;
      await _controller.reverse();
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _dismissTimer.cancel();
    _controller.dispose();
    super.dispose();
  }

  String _goalTitle() {
    final penalty = widget.event['penalty'] == true;
    final ownGoal = widget.event['ownGoal'] == true;
    if (ownGoal) return 'OWN GOAL!';
    if (penalty) return 'PENALTY GOAL!';
    return 'GOAL!';
  }

  String _subtitle() {
    final scorer = (widget.event['scorer'] ?? '').toString().trim();
    final minute = (widget.event['minute'] ?? 0).toString();
    final penalty = widget.event['penalty'] == true;
    final ownGoal = widget.event['ownGoal'] == true;
    final suffix = penalty
        ? ' (p)'
        : ownGoal
            ? ' (OG)'
            : '';

    if (scorer.isEmpty) return "$minute'$suffix";
    return "$scorer$suffix  •  $minute'";
  }

  Color _accentColor() {
    if (widget.event['ownGoal'] == true) return const Color(0xFFFF5252);
    if (widget.event['penalty'] == true) return const Color(0xFFFFD54F);
    return const Color(0xFF00E5FF);
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor();
    final penalty = widget.event['penalty'] == true;
    final ownGoal = widget.event['ownGoal'] == true;
const _gold = Color(0xFFFFD700);
    return Positioned.fill(
      child: IgnorePointer(
        child: Material(
          color: Colors.transparent,
          child: FadeTransition(
            opacity: _fade,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: Container(
                color: Colors.black.withOpacity(0.72),
                child: Stack(
                  children: [
                    ..._dots.map(
                      (d) => Positioned(
                        left: MediaQuery.of(context).size.width * d.left,
                        top: MediaQuery.of(context).size.height * d.top,
                        child: Opacity(
                          opacity: (0.15 + (1 - d.delay) * 0.75).clamp(0.0, 1.0),
                          child: Container(
                            width: d.size,
                            height: d.size,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: d.delay > 0.66 ? _gold.withOpacity(0.9) : accent.withOpacity(0.9),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: ScaleTransition(
                        scale: _scale,
                        child: Container(
                          width: min(MediaQuery.of(context).size.width * 0.86, 420),
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF101C2C).withOpacity(0.98),
                                const Color(0xFF0B1624).withOpacity(0.98),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(color: accent.withOpacity(0.34), width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withOpacity(0.22),
                                blurRadius: 34,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accent.withOpacity(0.16),
                                  border: Border.all(color: accent.withOpacity(0.28)),
                                ),
                                child: Icon(
                                  penalty
                                      ? Icons.sports_soccer
                                      : ownGoal
                                          ? Icons.warning_amber_rounded
                                          : Icons.celebration_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _goalTitle(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.bebasNeue(
                                  fontSize: 40,
                                  color: Colors.white,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _subtitle(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.montserrat(
                                  color: Colors.white70,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white.withOpacity(0.05),
                                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _scorePill(
                                        label: widget.teamA,
                                        value: widget.scoreA,
                                        accent: widget.scoreA >= widget.scoreB ? _overlayGold : Colors.white70,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      'VS',
                                      style: GoogleFonts.montserrat(
                                        color: Colors.white38,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _scorePill(
                                        label: widget.teamB,
                                        value: widget.scoreB,
                                        accent: widget.scoreB >= widget.scoreA ? _overlayGold : Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                widget.elapsed,
                                style: GoogleFonts.montserrat(
                                  color: Colors.white54,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _scorePill({
    required String label,
    required int value,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.montserrat(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$value',
            style: GoogleFonts.bebasNeue(
              color: Colors.white,
              fontSize: 28,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchEndOverlay extends StatefulWidget {
  final String winnerText;
  final String teamA;
  final String teamB;
  final int scoreA;
  final int scoreB;
  final int? penA;
  final int? penB;
  final VoidCallback onDismissed;

  const _MatchEndOverlay({
    required this.winnerText,
    required this.teamA,
    required this.teamB,
    required this.scoreA,
    required this.scoreB,
    required this.penA,
    required this.penB,
    required this.onDismissed,
  });

  @override
  State<_MatchEndOverlay> createState() => _MatchEndOverlayState();
}

class _MatchEndOverlayState extends State<_MatchEndOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Timer _dismissTimer;
  final _rnd = Random();
  final List<_ConfettiDot> _dots = [];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 32; i++) {
      _dots.add(
        _ConfettiDot(
          left: _rnd.nextDouble(),
          top: _rnd.nextDouble(),
          size: 5 + _rnd.nextDouble() * 8,
          delay: _rnd.nextDouble(),
        ),
      );
    }

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 220),
    );

    _fade = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _scale = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _controller.forward();

    _dismissTimer = Timer(const Duration(milliseconds: 2600), () async {
      if (!mounted) return;
      await _controller.reverse();
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _dismissTimer.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final winnerKnown = widget.winnerText.trim().isNotEmpty && widget.winnerText != 'FULL TIME';
    final accent = winnerKnown ? _overlayGold : _overlayAccent;
 const _violet = Color(0xFFBA68C8);
    return Positioned.fill(
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fade,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              color: Colors.black.withOpacity(0.76),
              child: Stack(
                children: [
                  ..._dots.map(
                    (d) => Positioned(
                      left: MediaQuery.of(context).size.width * d.left,
                      top: MediaQuery.of(context).size.height * d.top,
                      child: Opacity(
                        opacity: (0.12 + (1 - d.delay) * 0.78).clamp(0.0, 1.0),
                        child: Container(
                          width: d.size,
                          height: d.size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: d.delay > 0.66 ? _overlayGold.withOpacity(0.9) : _overlayAccent.withOpacity(0.9),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: ScaleTransition(
                      scale: _scale,
                      child: Container(
                        width: min(MediaQuery.of(context).size.width * 0.86, 420),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF101C2C).withOpacity(0.98),
                              const Color(0xFF0B1624).withOpacity(0.98),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(color: accent.withOpacity(0.34), width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withOpacity(0.22),
                              blurRadius: 34,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 74,
                              height: 74,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withOpacity(0.16),
                                border: Border.all(color: accent.withOpacity(0.28)),
                              ),
                              child: Icon(
                                winnerKnown ? Icons.emoji_events_rounded : Icons.flag_rounded,
                                color: Colors.white,
                                size: 36,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'FULL TIME',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.bebasNeue(
                                fontSize: 40,
                                color: Colors.white,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              winnerKnown ? 'Winner: ${widget.winnerText}' : 'Match ended',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.montserrat(
                                color: Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                color: Colors.white.withOpacity(0.05),
                                border: Border.all(color: Colors.white.withOpacity(0.08)),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _MatchEndScorePill(
                                          label: widget.teamA,
                                          value: widget.scoreA,
                                          accent: widget.scoreA >= widget.scoreB ? _overlayGold : Colors.white70,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'VS',
                                        style: GoogleFonts.montserrat(
                                          color: Colors.white38,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _MatchEndScorePill(
                                          label: widget.teamB,
                                          value: widget.scoreB,
                                          accent: widget.scoreB >= widget.scoreA ? _overlayGold : Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (widget.penA != null && widget.penB != null) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      'Pen ${widget.penA} - ${widget.penB}',
                                      style: GoogleFonts.montserrat(
                                        color: _violet,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _MatchEndPenaltyDots(
                                      a: widget.penA ?? 0,
                                      b: widget.penB ?? 0,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchEndScorePill extends StatelessWidget {
  final String label;
  final int value;
  final Color accent;

  const _MatchEndScorePill({
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.montserrat(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$value',
            style: GoogleFonts.bebasNeue(
              color: Colors.white,
              fontSize: 28,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchEndPenaltyDots extends StatelessWidget {
  final int a;
  final int b;

  const _MatchEndPenaltyDots({
    required this.a,
    required this.b,
  });

  @override
  Widget build(BuildContext context) {
    const total = 5;
    rowDots(int count, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        total,
        (i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Icon(
            i < count ? Icons.circle : Icons.circle_outlined,
            size: 8,
            color: i < count ? color : Colors.white38,
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        rowDots(a.clamp(0, total), _overlayGold),
        const SizedBox(height: 4),
        rowDots(b.clamp(0, total), _overlaySoftBlue),
      ],
    );
  }
}


class _ConfettiDot {
  final double left;
  final double top;
  final double size;
  final double delay;

  _ConfettiDot({
    required this.left,
    required this.top,
    required this.size,
    required this.delay,
  });
}
// 5) Demo KnockPlayerCustomizeScreen
