import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:confetti/confetti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'online_team_details_page.dart';

class OnlineLeagueStatsPage extends StatefulWidget {
  final String tournamentId;

  const OnlineLeagueStatsPage({
    super.key,
    required this.tournamentId,
  });

  @override
  State<OnlineLeagueStatsPage> createState() => _OnlineLeagueStatsPageState();
}

class _OnlineLeagueStatsPageState extends State<OnlineLeagueStatsPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _matchScrollController = ScrollController();
  late final ConfettiController _confettiController;

  String _searchQuery = '';
  bool _isGenerating = false;
  bool _championConfettiCheckInProgress = false;
  int? _autoScrolledMatchday;

  static const Color _bg1 = Color(0xFFEAF8FF);
  static const Color _bg2 = Color(0xFFDDEBFF);
  static const Color _bg3 = Color(0xFFE9DDFF);

  static const Color _sky = Color(0xFF38BDF8);
  static const Color _lavender = Color(0xFFC4B5FD);
  static const Color _lavenderSoft = Color(0xFFE9D5FF);

  static const Color _ink = Color(0xFF1F3B57);
  static const Color _inkSoft = Color(0xFF55708A);

  @override
  void initState() {
    super.initState();
    _confettiController =
        ConfettiController(duration: const Duration(seconds: 3));
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _matchScrollController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _normalizeText(dynamic value) {
    return (value ?? '').toString().trim();
  }

  String _normalizeStatus(dynamic value) {
    return (value ?? '').toString().trim().toLowerCase();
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

  Map<String, String> _buildTeamLogoMap(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
  ) {
    final map = <String, String>{};

    for (final doc in participants) {
      final data = doc.data();
      final teamName = _teamNameFromParticipant(data);
      final key = _teamKey(teamName);
      final logo = _teamLogoFromParticipant(data);

      if (!map.containsKey(key) && logo.isNotEmpty) {
        map[key] = logo;
      }
    }

    return map;
  }

  String _statusLabel(String raw) {
    final v = raw.trim().toLowerCase();
    if (v == 'live' || v == 'ongoing') return 'Live 🔴';
    if (v == 'completed' || v == 'finished') return 'Completed ✅';
    if (v == 'pending_verification' || v == 'pending') return 'Pending ⏳';
    if (v == 'disputed') return 'Disputed ⚠️';
    return 'Upcoming';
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
    return const Color(0xFF7C3AED);
  }

  bool _isCompletedMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'completed' || status == 'finished';
  }

  bool _isLiveMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'live' || status == 'ongoing';
  }

  bool _isPendingMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'pending_verification' || status == 'pending';
  }

  int _matchStatusRank(Map<String, dynamic> data) {
    if (_isLiveMatch(data) || _isPendingMatch(data)) return 0;
    if (_normalizeStatus(data['status']) == 'upcoming') return 1;
    if (_isCompletedMatch(data)) return 2;
    return 1;
  }

  int _dayRank(List<QueryDocumentSnapshot<Map<String, dynamic>>> dayMatches) {
    final hasLive = dayMatches.any((m) => _isLiveMatch(m.data()));
    final hasPending = dayMatches.any((m) => _isPendingMatch(m.data()));
    final allCompleted = dayMatches.every((m) => _isCompletedMatch(m.data()));

    if (hasLive || hasPending) return 0;
    if (!allCompleted) return 1;
    return 2;
  }

  String _displayScore(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '0' : text;
  }

  Map<String, dynamic>? _pendingScoreData(Map<String, dynamic> data) {
    final pending = data['pendingScore'];
    if (pending is Map<String, dynamic>) return pending;
    if (pending is Map) return Map<String, dynamic>.from(pending);
    return null;
  }

  bool _hasEditLock(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return data['scoreEditLocked'] == true || status == 'disputed';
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

  Widget _teamAvatar(String? logoUrl, {double radius = 13}) {
    final url = (logoUrl ?? '').trim();

    if (url.isEmpty ||
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white,
        child: Icon(
          Icons.sports_soccer_rounded,
          color: _sky,
          size: radius + 4,
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.white,
      backgroundImage: NetworkImage(url),
    );
  }

  Future<void> _openTeamDetails(String teamName) async {
    if (teamName.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TeamDetailsPage(
          tournamentId: widget.tournamentId,
          teamName: teamName,
        ),
      ),
    );
  }

  Widget _winnerBanner(String winnerTeam) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFE0F2FE),
            Color(0xFFE9D5FF),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _sky.withOpacity(0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(color: _sky.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.7),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: Color(0xFFF59E0B),
              size: 34,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'LEAGUE CHAMPIONS 🏆',
                  style: TextStyle(
                    color: Color(0xFF1F3B57),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  winnerTeam,
                  style: const TextStyle(
                    color: Color(0xFF17324B),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Finished at the top of the table',
                  style: TextStyle(
                    color: Color(0xFF4B6B88),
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

  Future<void> _maybeCelebrateWinner(String? winnerTeam, bool allCompleted) async {
    if (!allCompleted || winnerTeam == null || winnerTeam.isEmpty) return;
    if (_championConfettiCheckInProgress) return;

    _championConfettiCheckInProgress = true;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      final seenRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId)
          .collection('champion_views')
          .doc(uid);

      final seenDoc = await seenRef.get();
      if (seenDoc.exists) return;

      _confettiController.play();
      await seenRef.set({
        'winnerTeam': winnerTeam,
        'seenAt': FieldValue.serverTimestamp(),
      });
    } finally {
      _championConfettiCheckInProgress = false;
    }
  }

  Future<bool?> _confirmFixtureGeneration({
    required int currentCount,
    required int maxTeams,
  }) async {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final allJoined = maxTeams > 0 && currentCount >= maxTeams;
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Lock and Create Fixtures?',
            style: TextStyle(color: _ink),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'After you create matches:',
                style: TextStyle(color: _inkSoft),
              ),
              const SizedBox(height: 10),
              Text(
                '• No more teams can join\n• No more matches can be regenerated',
                style: TextStyle(
                  color: _inkSoft,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Current teams joined: $currentCount / ${maxTeams == 0 ? '-' : maxTeams}',
                style: const TextStyle(
                  color: Color(0xFF7C3AED),
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!allJoined) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _lavender.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _lavender.withOpacity(0.35),
                    ),
                  ),
                  child: Text(
                    'Not all teams have joined yet. You can still proceed, but this will lock the tournament immediately.',
                    style: TextStyle(
                      color: _inkSoft,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: _ink),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _sky,
                foregroundColor: _ink,
              ),
              child: const Text('Proceed'),
            ),
          ],
        );
      },
    );
  }

  Future<bool?> _askLegCount() async {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Choose Match Format',
            style: TextStyle(color: _ink),
          ),
          content: Text(
            'Single leg means each team plays once.\nDouble leg means home and away matches.',
            style: TextStyle(color: _inkSoft, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Single Leg',
                style: TextStyle(color: _ink),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _sky,
                foregroundColor: _ink,
              ),
              child: const Text('Double Leg'),
            ),
          ],
        );
      },
    );
  }

  List<String> _uniqueTeamNamesFromParticipants(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
  ) {
    final teams = <String>[];
    final seen = <String>{};

    for (final doc in participants) {
      final teamName = _teamNameFromParticipant(doc.data());
      final key = _teamKey(teamName);
      if (seen.contains(key)) continue;
      seen.add(key);
      teams.add(teamName);
    }

    return teams;
  }

  QueryDocumentSnapshot<Map<String, dynamic>>? _participantForTeam(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    String teamName,
  ) {
    final key = _teamKey(teamName);
    for (final doc in participants) {
      final docKey = _teamKey(_teamNameFromParticipant(doc.data()));
      if (docKey == key) return doc;
    }
    return null;
  }

  String? _currentUserTeamName(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    String? currentUserId,
  ) {
    if (currentUserId == null) return null;

    for (final doc in participants) {
      final data = doc.data();
      final userId = (data['userId'] ?? '').toString();
      if (userId == currentUserId || doc.id == currentUserId) {
        return _teamNameFromParticipant(data);
      }
    }

    return null;
  }

  List<Map<String, dynamic>> _buildRoundRobinFixtures({
    required List<String> teams,
    required bool doubleLeg,
  }) {
    final fixtures = <Map<String, dynamic>>[];

    final workingTeams = List<String>.from(teams);
    const bye = '__BYE__';

    if (workingTeams.length.isOdd) {
      workingTeams.add(bye);
    }

    final total = workingTeams.length;
    final rounds = total - 1;
    final half = total ~/ 2;

    int matchday = 1;

    for (int round = 0; round < rounds; round++) {
      for (int i = 0; i < half; i++) {
        final home = workingTeams[i];
        final away = workingTeams[total - 1 - i];

        if (home == bye || away == bye) continue;

        fixtures.add({
          'homeTeam': home,
          'awayTeam': away,
          'teamA': home,
          'teamB': away,
          'scoreA': 0,
          'scoreB': 0,
          'status': 'upcoming',
          'matchday': matchday,
          'leg': 1,
          'round': round + 1,
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (doubleLeg) {
          fixtures.add({
            'homeTeam': away,
            'awayTeam': home,
            'teamA': away,
            'teamB': home,
            'scoreA': 0,
            'scoreB': 0,
            'status': 'upcoming',
            'matchday': matchday + rounds,
            'leg': 2,
            'round': round + 1,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }

      final fixed = workingTeams.first;
      final rest = workingTeams.sublist(1);
      rest.insert(0, rest.removeLast());
      workingTeams
        ..clear()
        ..add(fixed)
        ..addAll(rest);

      matchday++;
    }

    return fixtures;
  }

  List<Map<String, dynamic>> _buildMergedStandingsRows(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> standingsDocs,
  ) {
    final rows = <Map<String, dynamic>>[];
    final existing = <String>{};

    for (final doc in standingsDocs) {
      final data = doc.data();
      final teamName = (data['teamName'] ?? '').toString().trim();
      if (teamName.isEmpty) continue;

      rows.add({
        'teamName': teamName,
        'played': _toInt(data['played']),
        'win': _toInt(data['win']),
        'draw': _toInt(data['draw']),
        'loss': _toInt(data['loss']),
        'points': _toInt(data['points']),
        'gf': _toInt(data['gf']),
        'ga': _toInt(data['ga']),
        'gd': _toInt(data['gd']),
      });

      existing.add(_teamKey(teamName));
    }

    for (final participant in participants) {
      final teamName = _teamNameFromParticipant(participant.data());
      final key = _teamKey(teamName);
      if (existing.contains(key)) continue;

      rows.add({
        'teamName': teamName,
        'played': 0,
        'win': 0,
        'draw': 0,
        'loss': 0,
        'points': 0,
        'gf': 0,
        'ga': 0,
        'gd': 0,
      });
    }

    rows.sort((a, b) {
      final pts = _toInt(b['points']).compareTo(_toInt(a['points']));
      if (pts != 0) return pts;

      final gd = _toInt(b['gd']).compareTo(_toInt(a['gd']));
      if (gd != 0) return gd;

      final win = _toInt(b['win']).compareTo(_toInt(a['win']));
      if (win != 0) return win;

      final gf = _toInt(b['gf']).compareTo(_toInt(a['gf']));
      if (gf != 0) return gf;

      return (a['teamName'] ?? '').toString().compareTo(
            (b['teamName'] ?? '').toString(),
          );
    });

    return rows;
  }

  String _winnerFromRowsAndMatches(
    List<Map<String, dynamic>> rows,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) {
    if (rows.isEmpty) return '';

    final allCompleted =
        matches.isNotEmpty && matches.every((m) => _isCompletedMatch(m.data()));
    if (!allCompleted) return '';

    final sorted = List<Map<String, dynamic>>.from(rows);
    sorted.sort((a, b) {
      final pts = _toInt(b['points']).compareTo(_toInt(a['points']));
      if (pts != 0) return pts;

      final gd = _toInt(b['gd']).compareTo(_toInt(a['gd']));
      if (gd != 0) return gd;

      final gf = _toInt(b['gf']).compareTo(_toInt(a['gf']));
      if (gf != 0) return gf;

      return (a['teamName'] ?? '').toString().compareTo(
            (b['teamName'] ?? '').toString(),
          );
    });

    return (sorted.first['teamName'] ?? '').toString();
  }

  Future<void> _recalculateStandingsAndTournamentMeta() async {
    final tournamentRef = FirebaseFirestore.instance
        .collection('online_tournaments')
        .doc(widget.tournamentId);

    final participantsRef = tournamentRef.collection('participants');
    final matchesRef = tournamentRef.collection('matches');
    final standingsRef = tournamentRef.collection('standings');

    final participantsSnap = await participantsRef.get();
    final matchesSnap = await matchesRef.get();
    final existingStandingsSnap = await standingsRef.get();

    final rows = <String, Map<String, dynamic>>{};
    final seen = <String>{};

    for (final doc in participantsSnap.docs) {
      final teamName = _teamNameFromParticipant(doc.data());
      final key = _teamKey(teamName);
      if (seen.contains(key)) continue;
      seen.add(key);

      rows[key] = {
        'teamName': teamName,
        'played': 0,
        'win': 0,
        'draw': 0,
        'loss': 0,
        'points': 0,
        'gf': 0,
        'ga': 0,
        'gd': 0,
      };
    }

    final completedMatches = matchesSnap.docs
        .where((doc) => _isCompletedMatch(doc.data()))
        .toList();

    completedMatches.sort((a, b) {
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

    for (final matchDoc in completedMatches) {
      final data = matchDoc.data();
      final homeTeam = _normalizeText(data['homeTeam'] ?? data['teamA']);
      final awayTeam = _normalizeText(data['awayTeam'] ?? data['teamB']);
      final homeScore = _toInt(data['scoreA']);
      final awayScore = _toInt(data['scoreB']);

      if (homeTeam.isEmpty || awayTeam.isEmpty) continue;

      final homeKey = _teamKey(homeTeam);
      final awayKey = _teamKey(awayTeam);

      rows.putIfAbsent(homeKey, () {
        return {
          'teamName': homeTeam,
          'played': 0,
          'win': 0,
          'draw': 0,
          'loss': 0,
          'points': 0,
          'gf': 0,
          'ga': 0,
          'gd': 0,
        };
      });

      rows.putIfAbsent(awayKey, () {
        return {
          'teamName': awayTeam,
          'played': 0,
          'win': 0,
          'draw': 0,
          'loss': 0,
          'points': 0,
          'gf': 0,
          'ga': 0,
          'gd': 0,
        };
      });

      final home = rows[homeKey]!;
      final away = rows[awayKey]!;

      home['played'] = _toInt(home['played']) + 1;
      away['played'] = _toInt(away['played']) + 1;

      home['gf'] = _toInt(home['gf']) + homeScore;
      home['ga'] = _toInt(home['ga']) + awayScore;

      away['gf'] = _toInt(away['gf']) + awayScore;
      away['ga'] = _toInt(away['ga']) + homeScore;

      if (homeScore > awayScore) {
        home['win'] = _toInt(home['win']) + 1;
        home['points'] = _toInt(home['points']) + 3;
        away['loss'] = _toInt(away['loss']) + 1;
      } else if (awayScore > homeScore) {
        away['win'] = _toInt(away['win']) + 1;
        away['points'] = _toInt(away['points']) + 3;
        home['loss'] = _toInt(home['loss']) + 1;
      } else {
        home['draw'] = _toInt(home['draw']) + 1;
        away['draw'] = _toInt(away['draw']) + 1;
        home['points'] = _toInt(home['points']) + 1;
        away['points'] = _toInt(away['points']) + 1;
      }

      home['gd'] = _toInt(home['gf']) - _toInt(home['ga']);
      away['gd'] = _toInt(away['gf']) - _toInt(away['ga']);
    }

    final batch = FirebaseFirestore.instance.batch();

    for (final doc in existingStandingsSnap.docs) {
      batch.delete(doc.reference);
    }

    for (final entry in rows.entries) {
      batch.set(standingsRef.doc(entry.key), {
        ...entry.value,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();

    final sortedRows = rows.values.toList()
      ..sort((a, b) {
        final pts = _toInt(b['points']).compareTo(_toInt(a['points']));
        if (pts != 0) return pts;

        final gd = _toInt(b['gd']).compareTo(_toInt(a['gd']));
        if (gd != 0) return gd;

        final win = _toInt(b['win']).compareTo(_toInt(a['win']));
        if (win != 0) return win;

        return (a['teamName'] ?? '').toString().compareTo(
              (b['teamName'] ?? '').toString(),
            );
      });

    final allCompleted =
        matchesSnap.docs.isNotEmpty && matchesSnap.docs.every((doc) {
      return _isCompletedMatch(doc.data());
    });

    final anyLive = matchesSnap.docs.any((doc) => _isLiveMatch(doc.data()));
    final status = allCompleted
        ? 'completed'
        : (anyLive
            ? 'live'
            : (matchesSnap.docs.isNotEmpty ? 'ongoing' : 'upcoming'));

    final winnerTeam =
        allCompleted && sortedRows.isNotEmpty ? sortedRows.first['teamName'] : null;

    await tournamentRef.set({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
      if (winnerTeam != null) 'winnerTeam': winnerTeam,
      if (winnerTeam == null) 'winnerTeam': FieldValue.delete(),
    }, SetOptions(merge: true));
  }

  Future<void> _generateMatches({
    required bool doubleLeg,
  }) async {
    setState(() {
      _isGenerating = true;
    });

    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      final participantsSnap =
          await tournamentRef.collection('participants').get();
      final teams = _uniqueTeamNamesFromParticipants(participantsSnap.docs);

      if (teams.length < 4) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Minimum 4 teams required')),
        );
        return;
      }

      final matchesRef = tournamentRef.collection('matches');
      final standingsRef = tournamentRef.collection('standings');

      final oldMatches = await matchesRef.get();
      final oldStandings = await standingsRef.get();

      final batch = FirebaseFirestore.instance.batch();

      for (final doc in oldMatches.docs) {
        batch.delete(doc.reference);
      }
      for (final doc in oldStandings.docs) {
        batch.delete(doc.reference);
      }

      final fixtures = _buildRoundRobinFixtures(
        teams: teams,
        doubleLeg: doubleLeg,
      );

      for (final fixture in fixtures) {
        batch.set(matchesRef.doc(), {
          ...fixture,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      for (final team in teams) {
        final key = _teamKey(team);
        batch.set(standingsRef.doc(key), {
          'teamName': team,
          'played': 0,
          'win': 0,
          'draw': 0,
          'loss': 0,
          'points': 0,
          'gf': 0,
          'ga': 0,
          'gd': 0,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      batch.set(tournamentRef, {
        'status': 'ongoing',
        'updatedAt': FieldValue.serverTimestamp(),
        'winnerTeam': FieldValue.delete(),
        'matchesGenerated': true,
        'fixturesLocked': true,
        'leagueMode': doubleLeg ? 'double' : 'single',
      }, SetOptions(merge: true));

      await batch.commit();
      await _recalculateStandingsAndTournamentMeta();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Matches generated successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to generate matches: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _editMatchDialog(
    DocumentSnapshot<Map<String, dynamic>> matchDoc,
  ) async {
    final data = matchDoc.data() ?? <String, dynamic>{};

    final homeController = TextEditingController(
      text: _displayScore(data['scoreA']),
    );
    final awayController = TextEditingController(
      text: _displayScore(data['scoreB']),
    );

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Update Match',
            style: TextStyle(color: _ink),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dialogTeamLabel(data['homeTeam'] ?? data['teamA'] ?? '-'),
                const SizedBox(height: 8),
                TextField(
                  controller: homeController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: _ink),
                  decoration: _inputDecoration('Home score'),
                ),
                const SizedBox(height: 12),
                _dialogTeamLabel(data['awayTeam'] ?? data['teamB'] ?? '-'),
                const SizedBox(height: 8),
                TextField(
                  controller: awayController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: _ink),
                  decoration: _inputDecoration('Away score'),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _bg1.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _sky.withOpacity(0.18)),
                  ),
                  child: Text(
                    'Host updates are applied immediately and marked completed.',
                    style: TextStyle(
                      color: _inkSoft,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: _ink),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _sky,
                foregroundColor: _ink,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    homeController.dispose();
    awayController.dispose();

    if (shouldSave != true) return;

    final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
    final awayScore = int.tryParse(awayController.text.trim()) ?? 0;

    await matchDoc.reference.set({
      'scoreA': homeScore,
      'scoreB': awayScore,
      'status': 'completed',
      'pendingScore': FieldValue.delete(),
      'scoreEditLocked': false,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _recalculateStandingsAndTournamentMeta();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Match updated')),
    );
  }

  Future<void> _playerSubmitScoreDialog(
    DocumentSnapshot<Map<String, dynamic>> matchDoc, {
    required String currentUserId,
    required String currentUserTeamName,
    required bool isHomeOwner,
    required bool isAwayOwner,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
  }) async {
    final data = matchDoc.data() ?? <String, dynamic>{};

    if (_hasEditLock(data)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Score editing is locked for this match')),
      );
      return;
    }

    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '-').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '-').toString();

    final homeController = TextEditingController(
      text: _displayScore(data['scoreA']),
    );
    final awayController = TextEditingController(
      text: _displayScore(data['scoreB']),
    );

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Submit Score for Approval',
            style: TextStyle(color: _ink),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your team: $currentUserTeamName',
                  style: TextStyle(color: _inkSoft),
                ),
                const SizedBox(height: 6),
                Text(
                  isHomeOwner
                      ? 'You are the home team owner'
                      : 'You are the away team owner',
                  style: TextStyle(color: _inkSoft),
                ),
                const SizedBox(height: 12),
                _dialogTeamLabel(homeTeam),
                const SizedBox(height: 8),
                TextField(
                  controller: homeController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: _ink),
                  decoration: _inputDecoration('Home score'),
                ),
                const SizedBox(height: 12),
                _dialogTeamLabel(awayTeam),
                const SizedBox(height: 8),
                TextField(
                  controller: awayController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: _ink),
                  decoration: _inputDecoration('Away score'),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _bg1.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _sky.withOpacity(0.18)),
                  ),
                  child: Text(
                    'The other team will accept or reject this score. If it is rejected, both teams will lose edit permission for this match and only the host can edit it.',
                    style: TextStyle(
                      color: _inkSoft,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: _ink),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _sky,
                foregroundColor: _ink,
              ),
              child: const Text('Submit'),
            ),
          ],
        );
      },
    );

    homeController.dispose();
    awayController.dispose();

    if (shouldSave != true) return;

    final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
    final awayScore = int.tryParse(awayController.text.trim()) ?? 0;

    final approverTeamName = isHomeOwner ? awayTeam : homeTeam;
    final approverDoc = _participantForTeam(participants, approverTeamName);
    final approverUserId = (approverDoc?.data()['userId'] ?? '').toString();

    await matchDoc.reference.set({
      'status': 'pending_verification',
      'pendingScore': {
        'submittedBy': currentUserId,
        'submittedByTeam': currentUserTeamName,
        'awaitingApprovalFrom': approverUserId,
        'awaitingTeamName': approverTeamName,
        'homeScore': homeScore,
        'awayScore': awayScore,
        'submittedAt': FieldValue.serverTimestamp(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Score submitted for approval')),
    );
  }

  Future<void> _acceptPendingScore(
    DocumentSnapshot<Map<String, dynamic>> matchDoc,
  ) async {
    final data = matchDoc.data() ?? <String, dynamic>{};
    final pending = _pendingScoreData(data);
    if (pending == null) return;

    final homeScore = _toInt(pending['homeScore']);
    final awayScore = _toInt(pending['awayScore']);

    await matchDoc.reference.set({
      'scoreA': homeScore,
      'scoreB': awayScore,
      'status': 'completed',
      'pendingScore': FieldValue.delete(),
      'scoreEditLocked': false,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _recalculateStandingsAndTournamentMeta();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Score accepted')),
    );
  }

  Future<void> _rejectPendingScore(
    DocumentSnapshot<Map<String, dynamic>> matchDoc,
  ) async {
    await matchDoc.reference.set({
      'status': 'disputed',
      'pendingScore': FieldValue.delete(),
      'scoreEditLocked': true,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Score rejected')),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _inkSoft),
      filled: true,
      fillColor: const Color(0xFFF8FBFF),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _sky),
      ),
    );
  }

  Widget _dialogTeamLabel(dynamic teamName) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        (teamName ?? '-').toString(),
        style: const TextStyle(
          color: _ink,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _teamSide({
    required String teamName,
    required String logoUrl,
    required bool isHome,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openTeamDetails(teamName),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          child: Row(
            children: [
              if (isHome) ...[
                _teamAvatar(logoUrl),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  teamName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: isHome ? TextAlign.left : TextAlign.right,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!isHome) ...[
                const SizedBox(width: 8),
                _teamAvatar(logoUrl),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _matchRowTeam({
    required String teamName,
    required String logoUrl,
    required bool isHome,
  }) {
    return _teamSide(
      teamName: teamName,
      logoUrl: logoUrl,
      isHome: isHome,
    );
  }

  Widget _smallActionButton({
    required String label,
    required IconData icon,
    required Color backgroundColor,
    required Color foregroundColor,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      height: 40,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
        ),
        label: Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _tableCell(
    String value,
    int flex, {
    Color? color,
    FontWeight? weight,
    TextAlign align = TextAlign.center,
    double fontSize = 13,
  }) {
    return Expanded(
      flex: flex,
      child: Text(
        value,
        textAlign: align,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color ?? _ink,
          fontWeight: weight,
          fontSize: fontSize,
        ),
      ),
    );
  }

  Widget _matchActionSection({
    required DocumentSnapshot<Map<String, dynamic>> matchDoc,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required bool isHost,
    required String? currentUserId,
  }) {
    final data = matchDoc.data() ?? <String, dynamic>{};
    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '-').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '-').toString();
    final status = _normalizeStatus(data['status']);
    final pending = _pendingScoreData(data);

    final currentUserTeamName =
        _currentUserTeamName(participants, currentUserId);
    final currentUserTeamKey =
        currentUserTeamName == null ? null : _teamKey(currentUserTeamName);

    final homeKey = _teamKey(homeTeam);
    final awayKey = _teamKey(awayTeam);

    final isHomeOwner = currentUserTeamKey == homeKey;
    final isAwayOwner = currentUserTeamKey == awayKey;
    final isParticipant = isHomeOwner || isAwayOwner;

    final awaitingApprovalFrom =
        (pending?['awaitingApprovalFrom'] ?? '').toString();
    final isApprover =
        currentUserId != null && currentUserId == awaitingApprovalFrom;

    if (isHost) {
      return Row(
        children: [
          Expanded(
            child: _smallActionButton(
              label: 'EDIT SCORE',
              icon: Icons.edit_rounded,
              backgroundColor: _lavender,
              foregroundColor: _ink,
              onTap: () => _editMatchDialog(matchDoc),
            ),
          ),
        ],
      );
    }

    if (pending != null) {
      if (isApprover) {
        return Row(
          children: [
            Expanded(
              child: _smallActionButton(
                label: 'ACCEPT',
                icon: Icons.check_circle_rounded,
                backgroundColor: const Color(0xFF86EFAC),
                foregroundColor: _ink,
                onTap: () => _acceptPendingScore(matchDoc),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _smallActionButton(
                label: 'REJECT',
                icon: Icons.close_rounded,
                backgroundColor: const Color(0xFFFCA5A5),
                foregroundColor: _ink,
                onTap: () => _rejectPendingScore(matchDoc),
              ),
            ),
          ],
        );
      }

      if (isParticipant) {
        return Row(
          children: [
            _chip(
              'Pending approval',
              _lavenderSoft.withOpacity(0.95),
              const Color(0xFF7C3AED),
            ),
          ],
        );
      }

      return const SizedBox.shrink();
    }

    if (status == 'completed') {
      if (isHomeOwner || isAwayOwner) {
        return Row(
          children: [
            _chip(
              'Completed',
              const Color(0xFFD1FAE5),
              const Color(0xFF16A34A),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    }

    if (isHomeOwner || isAwayOwner) {
      return Row(
        children: [
          Expanded(
            child: _smallActionButton(
              label: 'SUBMIT SCORE',
              icon: Icons.send_rounded,
              backgroundColor: _lavender,
              foregroundColor: _ink,
              onTap: () => _playerSubmitScoreDialog(
                matchDoc,
                currentUserId: currentUserId ?? '',
                currentUserTeamName: currentUserTeamName ?? '',
                isHomeOwner: isHomeOwner,
                isAwayOwner: isAwayOwner,
                participants: participants,
              ),
            ),
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Future<void> _handleMatchTap({
    required DocumentSnapshot<Map<String, dynamic>> matchDoc,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required bool isHost,
    required String? currentUserId,
  }) async {
    final data = matchDoc.data() ?? <String, dynamic>{};
    final locked = _hasEditLock(data);
    final pending = _pendingScoreData(data);

    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '-').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '-').toString();

    final currentUserTeamName =
        _currentUserTeamName(participants, currentUserId);
    final currentUserTeamKey =
        currentUserTeamName == null ? null : _teamKey(currentUserTeamName);

    final homeKey = _teamKey(homeTeam);
    final awayKey = _teamKey(awayTeam);

    final isHomeOwner = currentUserTeamKey == homeKey;
    final isAwayOwner = currentUserTeamKey == awayKey;

    final awaitingApprovalFrom =
        (pending?['awaitingApprovalFrom'] ?? '').toString();
    final isApprover =
        currentUserId != null && currentUserId == awaitingApprovalFrom;

    if (isHost) {
      await _editMatchDialog(matchDoc);
      return;
    }

    if (locked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Disputed match. Waiting for host resolution.'),
        ),
      );
      return;
    }

    if (pending != null && isApprover) {
      final accept = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: const Text(
              'Approve Result?',
              style: TextStyle(color: _ink),
            ),
            content: Text(
              'A result has been submitted for this match.\nTap Accept to make it official, or Reject to lock this match for players.',
              style: TextStyle(color: _inkSoft, height: 1.45),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text(
                  'Reject',
                  style: TextStyle(color: _ink),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF86EFAC),
                  foregroundColor: _ink,
                ),
                child: const Text('Accept'),
              ),
            ],
          );
        },
      );

      if (accept == true) {
        await _acceptPendingScore(matchDoc);
      } else if (accept == false) {
        await _rejectPendingScore(matchDoc);
      }
      return;
    }

    if (pending != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This result is waiting for approval')),
      );
      return;
    }

    if (isHomeOwner || isAwayOwner) {
      await _playerSubmitScoreDialog(
        matchDoc,
        currentUserId: currentUserId ?? '',
        currentUserTeamName: currentUserTeamName ?? '',
        isHomeOwner: isHomeOwner,
        isAwayOwner: isAwayOwner,
        participants: participants,
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No actions available for this match')),
    );
  }

  Widget _matchCard({
    required DocumentSnapshot<Map<String, dynamic>> matchDoc,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required Map<String, String> teamLogos,
    required bool isHost,
    required String? currentUserId,
  }) {
    final data = matchDoc.data() ?? <String, dynamic>{};
    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '-').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '-').toString();
    final homeKey = _teamKey(homeTeam);
    final awayKey = _teamKey(awayTeam);
    final homeLogo = teamLogos[homeKey] ?? '';
    final awayLogo = teamLogos[awayKey] ?? '';
    final scoreA = _displayScore(data['scoreA']);
    final scoreB = _displayScore(data['scoreB']);
    final status = (data['status'] ?? 'upcoming').toString();
    final pending = _pendingScoreData(data);

    final currentUserTeamName =
        _currentUserTeamName(participants, currentUserId);
    final currentUserTeamKey =
        currentUserTeamName == null ? null : _teamKey(currentUserTeamName);
    final isHomeOwner = currentUserTeamKey == homeKey;
    final isAwayOwner = currentUserTeamKey == awayKey;
    final canSeeParticipantStatus = isHost || isHomeOwner || isAwayOwner;

    final displayStatus = _normalizeStatus(status);
    final visibleStatus = displayStatus == 'disputed' && !canSeeParticipantStatus
        ? 'upcoming'
        : displayStatus;

    return InkWell(
      onTap: () => _handleMatchTap(
        matchDoc: matchDoc,
        participants: participants,
        isHost: isHost,
        currentUserId: currentUserId,
      ),
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.white,
              _bg2.withOpacity(0.35),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _sky.withOpacity(0.18)),
          boxShadow: [
            BoxShadow(
              color: _sky.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                _matchRowTeam(
                  teamName: homeTeam,
                  logoUrl: homeLogo,
                  isHome: true,
                ),
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _sky.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'VS',
                    style: TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _matchRowTeam(
                  teamName: awayTeam,
                  logoUrl: awayLogo,
                  isHome: false,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: _bg1.withOpacity(0.55),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _sky.withOpacity(0.12),
                ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Text(
                  '$scoreA - $scoreB',
                  key: ValueKey<String>('$scoreA-$scoreB'),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _statusBg(visibleStatus),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel(visibleStatus),
                    style: TextStyle(
                      color: _statusFg(visibleStatus),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                if (isHost)
                  const Icon(
                    Icons.edit,
                    color: Color(0xFF7C3AED),
                    size: 18,
                  ),
              ],
            ),
            if (pending != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _lavenderSoft.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _lavender.withOpacity(0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Submitted Score:',
                      style: TextStyle(
                        color: _inkSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${pending['homeScore']} - ${pending['awayScore']}',
                      style: const TextStyle(
                        color: Color(0xFF7C3AED),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Waiting for ${pending['awaitingTeamName'] ?? 'opponent'} approval',
                      style: const TextStyle(
                        color: Color(0xFF7C3AED),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            _matchActionSection(
              matchDoc: matchDoc,
              participants: participants,
              isHost: isHost,
              currentUserId: currentUserId,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMatchesSection({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required Map<String, String> teamLogos,
    required bool isHost,
    required String? currentUserId,
  }) {
    if (matches.isEmpty) {
      return Center(
        child: Text(
          'No matches yet',
          style: TextStyle(
            color: _inkSoft,
            fontSize: 16,
          ),
        ),
      );
    }

    final grouped = <int, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};

    for (final doc in matches) {
      final matchday = _toInt(doc.data()['matchday']);
      grouped.putIfAbsent(matchday, () => []);
      grouped[matchday]!.add(doc);
    }

    final sortedDays = grouped.keys.toList()
      ..sort((a, b) {
        final aRank = _dayRank(grouped[a]!);
        final bRank = _dayRank(grouped[b]!);
        if (aRank != bRank) return aRank.compareTo(bRank);
        return a.compareTo(b);
      });

    final visibleDays = <int>[];
    for (final day in sortedDays) {
      final dayMatches = grouped[day]!;
      final visibleMatches = dayMatches.where((m) {
        final data = m.data();
        final homeTeam =
            (data['homeTeam'] ?? data['teamA'] ?? '').toString().toLowerCase();
        final awayTeam =
            (data['awayTeam'] ?? data['teamB'] ?? '').toString().toLowerCase();

        if (_searchQuery.isEmpty) return true;
        return homeTeam.contains(_searchQuery) ||
            awayTeam.contains(_searchQuery);
      }).toList();

      if (visibleMatches.isNotEmpty) visibleDays.add(day);
    }

    if (visibleDays.isEmpty) {
      return Center(
        child: Text(
          'No matches found',
          style: TextStyle(
            color: _inkSoft,
            fontSize: 16,
          ),
        ),
      );
    }

    final dayKeys = <int, GlobalKey>{};
    final dayWidgets = <Widget>[];

    for (final day in visibleDays) {
      final key = GlobalKey();
      dayKeys[day] = key;

      final dayMatches = grouped[day]!.where((m) {
        final data = m.data();
        final homeTeam =
            (data['homeTeam'] ?? data['teamA'] ?? '').toString().toLowerCase();
        final awayTeam =
            (data['awayTeam'] ?? data['teamB'] ?? '').toString().toLowerCase();

        if (_searchQuery.isEmpty) return true;
        return homeTeam.contains(_searchQuery) ||
            awayTeam.contains(_searchQuery);
      }).toList();

      dayMatches.sort((a, b) {
        final aRank = _matchStatusRank(a.data());
        final bRank = _matchStatusRank(b.data());
        if (aRank != bRank) return aRank.compareTo(bRank);

        final aLeg = _toInt(a.data()['leg']);
        final bLeg = _toInt(b.data()['leg']);
        if (aLeg != bLeg) return aLeg.compareTo(bLeg);

        return a.id.compareTo(b.id);
      });

      dayWidgets.add(
        Padding(
          key: key,
          padding: const EdgeInsets.only(bottom: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFEFF7FF),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _sky.withOpacity(0.16)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Matchday $day',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...dayMatches.map(
                    (matchDoc) => _matchCard(
                      matchDoc: matchDoc,
                      participants: participants,
                      teamLogos: teamLogos,
                      isHost: isHost,
                      currentUserId: currentUserId,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final activeDay = visibleDays.firstWhere(
      (day) => _dayRank(grouped[day]!) == 0,
      orElse: () => -1,
    );

    if (activeDay != -1 && _autoScrolledMatchday != activeDay) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final ctx = dayKeys[activeDay]?.currentContext;
        if (ctx != null) {
          await Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeInOut,
            alignment: 0.35,
          );
        }
        if (mounted) {
          setState(() {
            _autoScrolledMatchday = activeDay;
          });
        }
      });
    }

    return ListView(
      controller: _matchScrollController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: dayWidgets,
    );
  }

  Widget _buildTableHeader() {
    const headerStyle = TextStyle(
      color: _ink,
      fontWeight: FontWeight.bold,
      fontSize: 12,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFE0F2FE),
            Color(0xFFE9D5FF),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _sky.withOpacity(0.16)),
      ),
      child: Row(
        children: const [
          Expanded(
            flex: 1,
            child: Text('#', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 4,
            child: Text('Team', textAlign: TextAlign.left, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('P', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('W', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('D', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('L', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('GF', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('GA', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('GD', textAlign: TextAlign.center, style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('PTS', textAlign: TextAlign.center, style: headerStyle),
          ),
        ],
      ),
    );
  }

  Widget _standingRowCard(Map<String, dynamic> row, int index) {
    final played = _toInt(row['played']);
    final win = _toInt(row['win']);
    final draw = _toInt(row['draw']);
    final loss = _toInt(row['loss']);
    final gf = _toInt(row['gf']);
    final ga = _toInt(row['ga']);
    final gd = _toInt(row['gd']);
    final points = _toInt(row['points']);
    final teamName = (row['teamName'] ?? '-').toString();

    final bool isTop1 = index == 0;
    final bool isTop2 = index == 1;
    final bool isTop3 = index == 2;

    final Color accentColor = isTop1
        ? const Color(0xFFF59E0B)
        : isTop2
            ? const Color(0xFF64748B)
            : isTop3
                ? const Color(0xFFB45309)
                : const Color(0xFF7C3AED);

    final Color bgColor = isTop1
        ? const Color(0xFFFFF7D6)
        : isTop2
            ? const Color(0xFFEFF4FF)
            : isTop3
                ? const Color(0xFFFFF1E6)
                : Colors.white;

    final String rankText = isTop1
        ? '🥇'
        : isTop2
            ? '🥈'
            : isTop3
                ? '🥉'
                : '${index + 1}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor.withOpacity(0.18),
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                rankText,
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w800,
                  fontSize: isTop1 || isTop2 || isTop3 ? 15 : 12,
                ),
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openTeamDetails(teamName),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  teamName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          _tableCell('$played', 1),
          _tableCell('$win', 1),
          _tableCell('$draw', 1),
          _tableCell('$loss', 1),
          _tableCell('$gf', 1),
          _tableCell('$ga', 1),
          _tableCell('$gd', 1),
          _tableCell(
            '$points',
            1,
            color: const Color(0xFF16A34A),
            weight: FontWeight.w800,
          ),
        ],
      ),
    );
  }

  Widget _buildTableSection({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> standingsDocs,
  }) {
    final mergedRows = _buildMergedStandingsRows(participants, standingsDocs);

    final filteredRows = mergedRows.where((row) {
      if (_searchQuery.isEmpty) return true;
      final teamName = (row['teamName'] ?? '').toString().toLowerCase();
      return teamName.contains(_searchQuery);
    }).toList();

    if (participants.isEmpty) {
      return Center(
        child: Text(
          'No teams yet',
          style: TextStyle(
            color: _inkSoft,
            fontSize: 16,
          ),
        ),
      );
    }

    if (filteredRows.isEmpty) {
      return Center(
        child: Text(
          'No teams match search',
          style: TextStyle(
            color: _inkSoft,
            fontSize: 16,
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        _buildTableHeader(),
        const SizedBox(height: 12),
        ...filteredRows.asMap().entries.map(
              (entry) => _standingRowCard(
                entry.value,
                entry.key,
              ),
            ),
      ],
    );
  }

  Widget _searchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(color: _ink),
        decoration: InputDecoration(
          hintText: 'Search team...',
          hintStyle: TextStyle(color: _inkSoft.withOpacity(0.75)),
          prefixIcon: const Icon(Icons.search, color: _ink),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _searchFocusNode.requestFocus();
                    });
                  },
                  icon: const Icon(Icons.close, color: _ink),
                ),
          filled: true,
          fillColor: Colors.white.withOpacity(0.88),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(
              color: _sky,
              width: 2,
            ),
          ),
        ),
        onTap: () {
          _searchFocusNode.requestFocus();
        },
        onChanged: (value) {
          setState(() {
            _searchQuery = value.toLowerCase().trim();
          });
        },
      ),
    );
  }

  Widget _championSection(String winnerTeam) {
    return _winnerBanner(winnerTeam);
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: _bg1,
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
              if (tournamentSnapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: _sky,
                  ),
                );
              }

              if (!tournamentSnapshot.hasData ||
                  !tournamentSnapshot.data!.exists) {
                return Center(
                  child: Text(
                    'Tournament not found',
                    style: TextStyle(color: _inkSoft),
                  ),
                );
              }

              final tournamentData =
                  tournamentSnapshot.data!.data() ?? <String, dynamic>{};
              final creatorId =
                  (tournamentData['creatorId'] ?? tournamentData['createdBy'] ?? '')
                      .toString();

              final isHost =
                  currentUserId != null && currentUserId == creatorId;
              final tournamentType =
                  (tournamentData['type'] ?? 'League').toString();
              final matchesGenerated =
                  (tournamentData['matchesGenerated'] ?? false) == true;

              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('online_tournaments')
                    .doc(widget.tournamentId)
                    .collection('participants')
                    .snapshots(),
                builder: (context, participantsSnapshot) {
                  final participants = participantsSnapshot.data?.docs ?? [];

                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: FirebaseFirestore.instance
                        .collection('online_tournaments')
                        .doc(widget.tournamentId)
                        .collection('matches')
                        .orderBy('matchday')
                        .snapshots(),
                    builder: (context, matchesSnapshot) {
                      final matches = matchesSnapshot.data?.docs ?? [];
                      final teamLogos = _buildTeamLogoMap(participants);

                      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: FirebaseFirestore.instance
                            .collection('online_tournaments')
                            .doc(widget.tournamentId)
                            .collection('standings')
                            .snapshots(),
                        builder: (context, standingsSnapshot) {
                          final standingsDocs = standingsSnapshot.data?.docs ?? [];
                          final mergedRows = _buildMergedStandingsRows(
                            participants,
                            standingsDocs,
                          );

                          final allCompleted = matches.isNotEmpty &&
                              matches.every((m) => _isCompletedMatch(m.data()));

                          final winnerTeam =
                              _winnerFromRowsAndMatches(mergedRows, matches);

                          if (allCompleted && winnerTeam.isNotEmpty) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted) return;
                              _maybeCelebrateWinner(winnerTeam, allCompleted);
                            });
                          } else if (!allCompleted) {
                            _championConfettiCheckInProgress = false;
                          }

                          return Stack(
                            children: [
                              NestedScrollView(
                                headerSliverBuilder: (context, innerBoxIsScrolled) {
                                  return [
                                    SliverAppBar(
                                      pinned: true,
                                      expandedHeight: 5,
                                      backgroundColor: const Color(0xFFF8FBFF),
                                      foregroundColor: _ink,
                                      elevation: 0,
                                      centerTitle: true,
                                      title: const Text(
                                        'League Stats',
                                        style: TextStyle(
                                          color: _ink,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      flexibleSpace: FlexibleSpaceBar(
                                        background: Container(
                                          decoration: const BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                Color(0xFFEAF8FF),
                                                Color(0xFFDDEBFF),
                                                Color(0xFFE9DDFF),
                                              ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                          ),
                                          child: const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                    SliverToBoxAdapter(child: _searchBar()),
                                    if (allCompleted && winnerTeam.isNotEmpty)
                                      SliverToBoxAdapter(
                                        child: _championSection(winnerTeam),
                                      ),
                                    if (isHost &&
                                        tournamentType == 'League' &&
                                        !matchesGenerated)
                                      SliverToBoxAdapter(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 4,
                                          ),
                                          child: SizedBox(
                                            width: double.infinity,
                                            height: 50,
                                            child: ElevatedButton.icon(
                                              onPressed: _isGenerating
                                                  ? null
                                                  : () async {
                                                      if (tournamentType != 'League') {
                                                        ScaffoldMessenger.of(context)
                                                            .showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                              'Only League tournaments can generate league matches here',
                                                            ),
                                                          ),
                                                        );
                                                        return;
                                                      }

                                                      final currentCount =
                                                          participants.length;
                                                      final teamCount =
                                                          (tournamentData['teamCount']
                                                                  is int)
                                                              ? tournamentData['teamCount']
                                                                  as int
                                                              : int.tryParse(
                                                                      (tournamentData['teamCount'] ??
                                                                              '0')
                                                                          .toString()) ??
                                                                  0;

                                                      final confirm =
                                                          await _confirmFixtureGeneration(
                                                        currentCount: currentCount,
                                                        maxTeams: teamCount,
                                                      );
                                                      if (confirm != true) return;

                                                      final doubleLeg =
                                                          await _askLegCount();
                                                      if (doubleLeg == null) return;

                                                      await _generateMatches(
                                                        doubleLeg: doubleLeg,
                                                      );
                                                    },
                                              icon: const Icon(Icons.auto_awesome),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: _sky,
                                                foregroundColor: _ink,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                              label: _isGenerating
                                                  ? const SizedBox(
                                                      width: 20,
                                                      height: 20,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2.5,
                                                        color: _ink,
                                                      ),
                                                    )
                                                  : const Text(
                                                      'Make Matches',
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SliverToBoxAdapter(child: SizedBox(height: 8)),
                                    SliverPersistentHeader(
  pinned: true,
  delegate: _TabBarHeaderDelegate(
    child: Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _sky.withOpacity(0.14),
        ),
      ),
      child: const TabBar(
        indicatorColor: Color(0xFF38BDF8),
        labelColor: Color(0xFF17324B),
        unselectedLabelColor: Color(0xFF7C3AED),
        tabs: [
          Tab(text: 'Matches'),
          Tab(text: 'Table'),
        ],
      ),
    ),
  ),
),
                                  ];
                                },
                                body: TabBarView(
                                  children: [
                                    _buildMatchesSection(
                                      matches: matches,
                                      participants: participants,
                                      teamLogos: teamLogos,
                                      isHost: isHost,
                                      currentUserId: currentUserId,
                                    ),
                                    _buildTableSection(
                                      participants: participants,
                                      standingsDocs: standingsDocs,
                                    ),
                                  ],
                                ),
                              ),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: ConfettiWidget(
                                      confettiController: _confettiController,
                                      blastDirectionality:
                                          BlastDirectionality.explosive,
                                      shouldLoop: false,
                                      emissionFrequency: 0.04,
                                      numberOfParticles: 28,
                                      gravity: 0.18,
                                      maxBlastForce: 14,
                                      minBlastForce: 6,
                                    ),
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
              );
            },
          ),
        ),
      ),
    );
  }
}
class _TabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;

  _TabBarHeaderDelegate({
    required this.child,
  });

  @override
  double get minExtent => 72;

  @override
  double get maxExtent => 72;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: 72,
      color: const Color(0xFFEAF8FF),
      alignment: Alignment.center,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: SizedBox(
        height: 56,
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabBarHeaderDelegate oldDelegate) {
    return false;
  }
}