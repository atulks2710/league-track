import 'package:appdemo/screens/online_team_details_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:confetti/confetti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';


class OnlineHybridTournamentStatsPage extends StatefulWidget {
  final String tournamentId;

  const OnlineHybridTournamentStatsPage({
    super.key,
    required this.tournamentId,
  });

  @override
  State<OnlineHybridTournamentStatsPage> createState() =>
      _OnlineHybridTournamentStatsPageState();
}

class _OnlineHybridTournamentStatsPageState
    extends State<OnlineHybridTournamentStatsPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _matchScrollController = ScrollController();

  late final ConfettiController _confettiController;

  String _searchQuery = '';
  bool _isGenerating = false;
  bool _isBusy = false;
  bool _autoAdvanceInProgress = false;
  bool _championConfettiCheckInProgress = false;
  String? _lastProgressSignature;
  String? _lastCelebratedWinner;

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
    if (v == 'bye') return 'Bye';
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

  bool _isCompletedMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'completed' || status == 'finished' || status == 'bye';
  }

  bool _isLiveMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'live' || status == 'ongoing';
  }

  bool _isPendingMatch(Map<String, dynamic> data) {
    final status = _normalizeStatus(data['status']);
    return status == 'pending_verification' || status == 'pending';
  }

  String _stageOf(Map<String, dynamic> data) {
    final raw = data['stage'];
    final stage = (raw ?? 'league').toString().trim().toLowerCase();
    return stage.isEmpty ? 'league' : stage;
  }

  int _stageRank(Map<String, dynamic> data) {
    final stage = _stageOf(data);
    if (stage == 'league') return 0;
    if (stage == 'semi_final' || stage == 'semifinal' || stage == 'semi') {
      return 1;
    }
    if (stage == 'final') return 2;
    return 3;
  }

  int _matchStatusRank(Map<String, dynamic> data) {
    if (_isLiveMatch(data) || _isPendingMatch(data)) return 0;
    if (_normalizeStatus(data['status']) == 'upcoming') return 1;
    if (_isCompletedMatch(data)) return 2;
    return 1;
  }

  int _matchOrderOf(Map<String, dynamic> data) {
    final order = _toInt(data['matchOrder']);
    if (order > 0) return order;

    final semiNumber = _toInt(data['semiNumber']);
    if (semiNumber > 0) return semiNumber;

    return _toInt(data['matchday']);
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

  bool _isPowerOfTwo(int value) {
    return value > 0 && (value & (value - 1)) == 0;
  }

  int _nextPowerOfTwo(int value) {
    if (value <= 1) return 1;
    var power = 1;
    while (power < value) {
      power <<= 1;
    }
    return power;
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

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _sortedMatches(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) {
    final sorted = List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
      matches,
    );

    sorted.sort((a, b) {
      final aData = a.data();
      final bData = b.data();

      final aCompleted = _isCompletedMatch(aData);
      final bCompleted = _isCompletedMatch(bData);

      if (aCompleted != bCompleted) {
        return aCompleted ? 1 : -1;
      }

      final aStage = _stageRank(aData);
      final bStage = _stageRank(bData);
      if (aStage != bStage) return aStage.compareTo(bStage);

      final aDay = _toInt(aData['matchday']);
      final bDay = _toInt(bData['matchday']);
      if (aDay != bDay) return aDay.compareTo(bDay);

      final aOrder = _matchOrderOf(aData);
      final bOrder = _matchOrderOf(bData);
      if (aOrder != bOrder) return aOrder.compareTo(bOrder);

      return a.id.compareTo(b.id);
    });

    return sorted;
  }

  String _winnerTeamFromScores({
    required String homeTeam,
    required String awayTeam,
    required int homeScore,
    required int awayScore,
    int? penaltyHome,
    int? penaltyAway,
  }) {
    if (homeScore > awayScore) return homeTeam;
    if (awayScore > homeScore) return awayTeam;

    if (penaltyHome == null || penaltyAway == null) return '';
    if (penaltyHome == penaltyAway) return '';

    return penaltyHome > penaltyAway ? homeTeam : awayTeam;
  }

  Widget _chip(
    String text,
    Color bgColor,
    Color textColor, {
    EdgeInsets padding =
        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  }) {
    return Container(
      padding: padding,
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

  Widget _winnerBanner(String winnerTeam, {String subtitle = 'Tournament Champion'}) {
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
                Text(
                  subtitle,
                  style: const TextStyle(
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
                  'Finished at the top of the bracket',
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

  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton.icon(
          onPressed: _isGenerating || _isBusy ? null : onTap,
          icon: Icon(icon, size: 18),
          style: ElevatedButton.styleFrom(
            backgroundColor: _lavender,
            foregroundColor: _ink,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 0,
          ),
          label: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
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
            'Single round robin means each team meets once.\nDouble round robin means home and away fixtures.',
            style: TextStyle(color: _inkSoft, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Single',
                style: TextStyle(color: _ink),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _sky,
                foregroundColor: _ink,
              ),
              child: const Text('Double'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _generateMatches({
    required bool doubleLeg,
  }) async {
    if (_isGenerating) return;

    setState(() {
      _isGenerating = true;
    });

    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      final participantsSnap =
          await tournamentRef.collection('participants').get();
      final matchesSnap = await tournamentRef.collection('matches').get();

      if (matchesSnap.docs.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Matches already generated')),
        );
        return;
      }

      final teams = _uniqueTeamNamesFromParticipants(participantsSnap.docs);

      if (teams.length < 2) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Minimum 2 teams required')),
        );
        return;
      }

      final fixtures = _buildRoundRobinFixtures(
        teams: teams,
        doubleLeg: doubleLeg,
      );

      final batch = FirebaseFirestore.instance.batch();
      final matchesRef = tournamentRef.collection('matches');

      for (final fixture in fixtures) {
        batch.set(matchesRef.doc(), fixture);
      }

      batch.set(
        tournamentRef,
        {
          'matchesGenerated': true,
          'fixturesGenerated': true,
          'status': 'ongoing',
          'currentStage': 'league',
          'playoffsGenerated': false,
          'finalGenerated': false,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      await batch.commit();
      await _recalculateStandingsAndTournamentMeta();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            doubleLeg
                ? 'Double round robin fixtures generated'
                : 'Single round robin fixtures generated',
          ),
        ),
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

  Future<void> _generateSemiFinals({
    required List<Map<String, dynamic>> standingsRows,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  }) async {
    if (_isBusy) return;

    setState(() {
      _isBusy = true;
    });

    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      await _createSemiFinals(
        tournamentRef,
        standingsRows,
        matches,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semi finals generated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to generate semi finals: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _generateFinal({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  }) async {
    if (_isBusy) return;

    setState(() {
      _isBusy = true;
    });

    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      await _createFinal(
        tournamentRef,
        matches,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Final generated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to generate final: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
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
          'winnerTeam': '',
          'stage': 'league',
          'matchday': matchday,
          'matchOrder': (fixtures.length + 1),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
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
            'winnerTeam': '',
            'stage': 'league',
            'matchday': matchday + rounds,
            'matchOrder': (fixtures.length + 1),
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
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

  Future<void> _createSemiFinals(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    List<Map<String, dynamic>> standingsRows,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) async {
    if (standingsRows.length < 4) return;

    final tournamentSnap = await tournamentRef.get();
    final playoffsGenerated =
        tournamentSnap.data()?['playoffsGenerated'] == true;
    if (playoffsGenerated) return;

    final semiExists = matches.any((m) => _stageOf(m.data()) == 'semi_final');
    if (semiExists) return;

    final top4 = standingsRows.take(4).toList();
    final team1 = (top4[0]['teamName'] ?? '').toString();
    final team2 = (top4[1]['teamName'] ?? '').toString();
    final team3 = (top4[2]['teamName'] ?? '').toString();
    final team4 = (top4[3]['teamName'] ?? '').toString();

    if (team1.isEmpty || team2.isEmpty || team3.isEmpty || team4.isEmpty) return;

    final matchesRef = tournamentRef.collection('matches');
    final batch = FirebaseFirestore.instance.batch();

    batch.set(matchesRef.doc(), {
      'homeTeam': team1,
      'awayTeam': team4,
      'teamA': team1,
      'teamB': team4,
      'scoreA': 0,
      'scoreB': 0,
      'status': 'upcoming',
      'winnerTeam': '',
      'stage': 'semi_final',
      'matchday': 1001,
      'semiNumber': 1,
      'matchOrder': 1,
      'roundLabel': 'Semi Final 1',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    batch.set(matchesRef.doc(), {
      'homeTeam': team2,
      'awayTeam': team3,
      'teamA': team2,
      'teamB': team3,
      'scoreA': 0,
      'scoreB': 0,
      'status': 'upcoming',
      'winnerTeam': '',
      'stage': 'semi_final',
      'matchday': 1002,
      'semiNumber': 2,
      'matchOrder': 2,
      'roundLabel': 'Semi Final 2',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    batch.set(tournamentRef, {
      'currentStage': 'semi_final',
      'playoffsGenerated': true,
      'updatedAt': FieldValue.serverTimestamp(),
      'qualifiedTeams': [team1, team2, team3, team4],
    }, SetOptions(merge: true));

    await batch.commit();
  }

  Future<void> _createFinal(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) async {
    final semiMatches =
        matches.where((m) => _stageOf(m.data()) == 'semi_final').toList();
    if (semiMatches.length < 2) return;
    if (!semiMatches.every((m) => _isCompletedMatch(m.data()))) return;

    final finalExists = matches.any((m) => _stageOf(m.data()) == 'final');
    if (finalExists) return;

    final winners = _winnersForMatches(semiMatches);
    if (winners.length < 2) return;

    final matchesRef = tournamentRef.collection('matches');
    final batch = FirebaseFirestore.instance.batch();

    batch.set(matchesRef.doc(), {
      'homeTeam': winners[0],
      'awayTeam': winners[1],
      'teamA': winners[0],
      'teamB': winners[1],
      'scoreA': 0,
      'scoreB': 0,
      'status': 'upcoming',
      'winnerTeam': '',
      'stage': 'final',
      'matchday': 2001,
      'matchOrder': 1,
      'roundLabel': 'Final',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    batch.set(tournamentRef, {
      'currentStage': 'final',
      'finalGenerated': true,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await batch.commit();
  }

  List<String> _winnersForMatches(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) {
    final winners = <String>[];
    for (final doc in matches) {
      final data = doc.data();
      final winner = (data['winnerTeam'] ?? '').toString().trim();
      if (winner.isNotEmpty) {
        winners.add(winner);
        continue;
      }

      if (_isCompletedMatch(data)) {
        final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '').toString();
        final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '').toString();
        final homeScore = _toInt(data['scoreA']);
        final awayScore = _toInt(data['scoreB']);
        final penaltyHome = data['penaltyHome'] == null
            ? null
            : _toInt(data['penaltyHome']);
        final penaltyAway = data['penaltyAway'] == null
            ? null
            : _toInt(data['penaltyAway']);

        final winnerTeam = _winnerTeamFromScores(
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          homeScore: homeScore,
          awayScore: awayScore,
          penaltyHome: penaltyHome,
          penaltyAway: penaltyAway,
        );
        if (winnerTeam.isNotEmpty) winners.add(winnerTeam);
      }
    }
    return winners;
  }

  Future<void> _finalizeChampion(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    String winnerTeam,
  ) async {
    if (winnerTeam.trim().isEmpty) return;
    await tournamentRef.set({
      'status': 'completed',
      'currentStage': 'completed',
      'winnerTeam': winnerTeam,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _recalculateStandingsAndTournamentMeta() async {
    final tournamentRef = FirebaseFirestore.instance
        .collection('online_tournaments')
        .doc(widget.tournamentId);

    final participantsSnap = await tournamentRef.collection('participants').get();
    final matchesSnap = await tournamentRef.collection('matches').get();
    final standingsRef = tournamentRef.collection('standings');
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

    final leagueMatches = matchesSnap.docs
        .where((doc) => _stageOf(doc.data()) == 'league')
        .toList();

    leagueMatches.sort((a, b) {
      final aDay = _toInt(a.data()['matchday']);
      final bDay = _toInt(b.data()['matchday']);
      if (aDay != bDay) return aDay.compareTo(bDay);
      final aOrder = _matchOrderOf(a.data());
      final bOrder = _matchOrderOf(b.data());
      if (aOrder != bOrder) return aOrder.compareTo(bOrder);
      return a.id.compareTo(b.id);
    });

    for (final matchDoc in leagueMatches) {
      final data = matchDoc.data();
      if (!_isCompletedMatch(data)) continue;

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
        final gf = _toInt(b['gf']).compareTo(_toInt(a['gf']));
        if (gf != 0) return gf;
        return (a['teamName'] ?? '').toString().compareTo(
              (b['teamName'] ?? '').toString(),
            );
      });

    final allLeagueCompleted =
        leagueMatches.isNotEmpty && leagueMatches.every((doc) => _isCompletedMatch(doc.data()));
    final anyLive = matchesSnap.docs.any((doc) => _isLiveMatch(doc.data()));
    final status = allLeagueCompleted
        ? 'ongoing'
        : (anyLive
            ? 'live'
            : (matchesSnap.docs.isNotEmpty ? 'ongoing' : 'upcoming'));

    final topTeam =
        sortedRows.isNotEmpty ? (sortedRows.first['teamName'] ?? '').toString() : '';

    await tournamentRef.set({
      'status': status,
      'currentStage': 'league',
      'updatedAt': FieldValue.serverTimestamp(),
      if (topTeam.isNotEmpty) 'winnerTeam': topTeam,
      if (topTeam.isEmpty) 'winnerTeam': FieldValue.delete(),
    }, SetOptions(merge: true));

    final semiMatches = matchesSnap.docs
        .where((doc) => _stageOf(doc.data()) == 'semi_final')
        .toList();
    final finalMatches = matchesSnap.docs
        .where((doc) => _stageOf(doc.data()) == 'final')
        .toList();

    final allSemisCompleted = semiMatches.length >= 2 &&
        semiMatches.every((doc) => _isCompletedMatch(doc.data()));
    final finalCompleted = finalMatches.isNotEmpty &&
        finalMatches.every((doc) => _isCompletedMatch(doc.data()));

    if (finalCompleted) {
      final finalWinner = _winnersForMatches(finalMatches).isNotEmpty
          ? _winnersForMatches(finalMatches).first
          : (finalMatches.first.data()['winnerTeam'] ?? '').toString();

      if (finalWinner.isNotEmpty) {
        await _finalizeChampion(tournamentRef, finalWinner);
      }
    }
  }

  Future<void> _editMatchDialog(
    DocumentSnapshot<Map<String, dynamic>> matchDoc,
  ) async {
    final data = matchDoc.data() ?? <String, dynamic>{};
    final isLeague = _stageOf(data) == 'league';

    final homeController = TextEditingController(
      text: _displayScore(data['scoreA']),
    );
    final awayController = TextEditingController(
      text: _displayScore(data['scoreB']),
    );

    final penaltyHomeController = TextEditingController(
      text: _displayScore(data['penaltyHome']),
    );
    final penaltyAwayController = TextEditingController(
      text: _displayScore(data['penaltyAway']),
    );

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            isLeague ? 'Update Match' : 'Update Knockout Match',
            style: const TextStyle(color: _ink),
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
                if (!isLeague) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Penalty Shootout',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: penaltyHomeController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: _ink),
                    decoration: _inputDecoration('Home penalties'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: penaltyAwayController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: _ink),
                    decoration: _inputDecoration('Away penalties'),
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
                      'If the match ends level, penalties decide the winner.',
                      style: TextStyle(
                        color: _inkSoft,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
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
              onPressed: () {
                final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
                final awayScore = int.tryParse(awayController.text.trim()) ?? 0;
                final penaltyHome =
                    int.tryParse(penaltyHomeController.text.trim());
                final penaltyAway =
                    int.tryParse(penaltyAwayController.text.trim());

                if (!isLeague &&
                    homeScore == awayScore &&
                    (penaltyHome == null || penaltyAway == null)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter penalty scores for a draw'),
                    ),
                  );
                  return;
                }

                if (!isLeague &&
                    homeScore == awayScore &&
                    penaltyHome != null &&
                    penaltyAway != null &&
                    penaltyHome == penaltyAway) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Penalty shootout must decide a winner'),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext, true);
              },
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
    penaltyHomeController.dispose();
    penaltyAwayController.dispose();

    if (shouldSave != true) return;

    final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
    final awayScore = int.tryParse(awayController.text.trim()) ?? 0;
    final penaltyHome = int.tryParse(penaltyHomeController.text.trim());
    final penaltyAway = int.tryParse(penaltyAwayController.text.trim());
    final isDraw = homeScore == awayScore;

    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '').toString();

    String winnerTeam = '';

    if (!isLeague) {
      winnerTeam = _winnerTeamFromScores(
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        homeScore: homeScore,
        awayScore: awayScore,
        penaltyHome: penaltyHome,
        penaltyAway: penaltyAway,
      );

      if (isDraw && winnerTeam.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Penalty shootout must decide a winner')),
        );
        return;
      }
    }

    final updateData = <String, dynamic>{
      'scoreA': homeScore,
      'scoreB': awayScore,
      'status': 'completed',
      'winnerTeam': winnerTeam,
      'pendingScore': FieldValue.delete(),
      'scoreEditLocked': false,
      'updatedAt': FieldValue.serverTimestamp(),
      'completedAt': FieldValue.serverTimestamp(),
    };

    if (isLeague) {
      updateData['penaltyHome'] = FieldValue.delete();
      updateData['penaltyAway'] = FieldValue.delete();
    } else if (isDraw) {
      updateData['penaltyHome'] = penaltyHome;
      updateData['penaltyAway'] = penaltyAway;
    } else {
      updateData['penaltyHome'] = FieldValue.delete();
      updateData['penaltyAway'] = FieldValue.delete();
    }

    await matchDoc.reference.set(updateData, SetOptions(merge: true));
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

    final isLeague = _stageOf(data) == 'league';

    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '-').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '-').toString();

    final homeController = TextEditingController(
      text: _displayScore(data['scoreA']),
    );
    final awayController = TextEditingController(
      text: _displayScore(data['scoreB']),
    );

    final penaltyHomeController = TextEditingController(
      text: _displayScore(data['penaltyHome']),
    );
    final penaltyAwayController = TextEditingController(
      text: _displayScore(data['penaltyAway']),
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
                if (!isLeague) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Penalty Shootout',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: penaltyHomeController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: _ink),
                    decoration: _inputDecoration('Home penalties'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: penaltyAwayController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: _ink),
                    decoration: _inputDecoration('Away penalties'),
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
                      'If the match is level, penalties decide the winner. The opponent can accept or reject the result.',
                      style: TextStyle(
                        color: _inkSoft,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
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
              onPressed: () {
                final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
                final awayScore = int.tryParse(awayController.text.trim()) ?? 0;
                final penaltyHome =
                    int.tryParse(penaltyHomeController.text.trim());
                final penaltyAway =
                    int.tryParse(penaltyAwayController.text.trim());

                if (!isLeague &&
                    homeScore == awayScore &&
                    (penaltyHome == null || penaltyAway == null)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter penalty scores for a draw'),
                    ),
                  );
                  return;
                }

                if (!isLeague &&
                    homeScore == awayScore &&
                    penaltyHome != null &&
                    penaltyAway != null &&
                    penaltyHome == penaltyAway) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Penalty shootout must decide a winner'),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext, true);
              },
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
    penaltyHomeController.dispose();
    penaltyAwayController.dispose();

    if (shouldSave != true) return;

    final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
    final awayScore = int.tryParse(awayController.text.trim()) ?? 0;
    final penaltyHome = int.tryParse(penaltyHomeController.text.trim());
    final penaltyAway = int.tryParse(penaltyAwayController.text.trim());
    final isDraw = homeScore == awayScore;

    final approverTeamName = isHomeOwner ? awayTeam : homeTeam;
    final approverDoc = _participantForTeam(participants, approverTeamName);
    final approverUserId = (approverDoc?.data()['userId'] ?? '').toString();

    final pendingScore = <String, dynamic>{
      'submittedBy': currentUserId,
      'submittedByTeam': currentUserTeamName,
      'awaitingApprovalFrom': approverUserId,
      'awaitingTeamName': approverTeamName,
      'homeScore': homeScore,
      'awayScore': awayScore,
      'submittedAt': FieldValue.serverTimestamp(),
    };

    if (!isLeague && isDraw) {
      pendingScore['penaltyHome'] = penaltyHome;
      pendingScore['penaltyAway'] = penaltyAway;
    }

    await matchDoc.reference.set({
      'status': 'pending_verification',
      'pendingScore': pendingScore,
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
    final penaltyHome =
        pending['penaltyHome'] == null ? null : _toInt(pending['penaltyHome']);
    final penaltyAway =
        pending['penaltyAway'] == null ? null : _toInt(pending['penaltyAway']);

    final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '').toString();
    final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '').toString();

    final winnerTeam = _winnerTeamFromScores(
      homeTeam: homeTeam,
      awayTeam: awayTeam,
      homeScore: homeScore,
      awayScore: awayScore,
      penaltyHome: penaltyHome,
      penaltyAway: penaltyAway,
    );

    final updateData = <String, dynamic>{
      'scoreA': homeScore,
      'scoreB': awayScore,
      'status': 'completed',
      'winnerTeam': winnerTeam,
      'pendingScore': FieldValue.delete(),
      'scoreEditLocked': false,
      'updatedAt': FieldValue.serverTimestamp(),
      'completedAt': FieldValue.serverTimestamp(),
    };

    if (homeScore == awayScore) {
      updateData['penaltyHome'] = penaltyHome;
      updateData['penaltyAway'] = penaltyAway;
    } else {
      updateData['penaltyHome'] = FieldValue.delete();
      updateData['penaltyAway'] = FieldValue.delete();
    }

    await matchDoc.reference.set(updateData, SetOptions(merge: true));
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

    if (status == 'completed' || status == 'finished' || status == 'bye') {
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

    if (status == 'disputed') {
      if (isHomeOwner || isAwayOwner) {
        return Row(
          children: [
            _chip(
              'Disputed',
              const Color(0xFFFEE2E2),
              const Color(0xFFDC2626),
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
        padding: const EdgeInsets.symmetric(
          vertical: 4,
          horizontal: 4,
        ),
        child: Column(
          children: [
            GestureDetector(
              onTap: () => _openTeamDetails(teamName),
              child: _teamAvatar(
                logoUrl,
                radius: 22,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              teamName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),

            const SizedBox(height: 4),

            Text(
              isHome ? 'HOME' : 'AWAY',
              style: TextStyle(
                color: isHome
                    ? const Color(0xFF0EA5E9)
                    : const Color(0xFF7C3AED),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    ),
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

    final stage = _stageOf(data);
    final stageLabel = stage == 'league'
        ? 'League'
        : stage == 'semi_final'
            ? 'Semi Final'
            : stage == 'final'
                ? 'Final'
                : 'Match';

    return InkWell(
      onTap: () => _handleMatchTap(
        matchDoc: matchDoc,
        participants: participants,
        isHost: isHost,
        currentUserId: currentUserId,
      ),
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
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
                _teamSide(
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
                _teamSide(
                  teamName: awayTeam,
                  logoUrl: awayLogo,
                  isHome: false,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _chip(
                  stageLabel,
                  const Color(0xFFE0F2FE),
                  _ink,
                ),
                const Spacer(),
                _chip(
                  _statusLabel(visibleStatus),
                  _statusBg(visibleStatus),
                  _statusFg(visibleStatus),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 12,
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
                  key: ValueKey<String>('$scoreA-$scoreB-$status'),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            if (_toInt(data['scoreA']) == _toInt(data['scoreB']) &&
                data['penaltyHome'] != null &&
                data['penaltyAway'] != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F3FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _lavender.withOpacity(0.25),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Penalty Shootout',
                      style: TextStyle(
                        color: Color(0xFF7C3AED),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${data['penaltyHome']} - ${data['penaltyAway']}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF7C3AED),
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                    if (pending['penaltyHome'] != null &&
                        pending['penaltyAway'] != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _lavender.withOpacity(0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Penalty Shootout',
                              style: TextStyle(
                                color: _inkSoft,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${pending['penaltyHome']} - ${pending['penaltyAway']}',
                              style: const TextStyle(
                                color: Color(0xFF7C3AED),
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

    final sortedMatches = _sortedMatches(matches);
    final filtered = sortedMatches.where((match) {
      final data = match.data();
      final homeTeam = (data['homeTeam'] ?? data['teamA'] ?? '').toString().toLowerCase();
      final awayTeam = (data['awayTeam'] ?? data['teamB'] ?? '').toString().toLowerCase();
      final stage = _stageOf(data);
      final stageLabel = stage == 'league'
          ? 'league'
          : stage == 'semi_final'
              ? 'semi'
              : stage == 'final'
                  ? 'final'
                  : stage;
      if (_searchQuery.isEmpty) return true;
      return homeTeam.contains(_searchQuery) ||
          awayTeam.contains(_searchQuery) ||
          stageLabel.contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'No matches match search',
          style: TextStyle(
            color: _inkSoft,
            fontSize: 16,
          ),
        ),
      );
    }

    final dayWidgets = <Widget>[];
    String? currentGroupKey;
    final currentGroup = <QueryDocumentSnapshot<Map<String, dynamic>>>[];

    void flushGroup() {
      if (currentGroup.isEmpty || currentGroupKey == null) return;

      String title;
      if (currentGroupKey!.startsWith('league_')) {
        final day = currentGroupKey!.replaceFirst('league_', '');
        title = 'Matchday $day';
      } else if (currentGroupKey == 'semi_final') {
        title = 'Semi Finals';
      } else if (currentGroupKey == 'final') {
        title = 'Final';
      } else {
        title = currentGroupKey!;
      }

      dayWidgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...currentGroup.map(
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
      );
      currentGroup.clear();
    }

    for (final match in filtered) {
      final data = match.data();
      final stage = _stageOf(data);
      final key = stage == 'league'
          ? 'league_${_toInt(data['matchday'])}'
          : stage;
      if (currentGroupKey != key) {
        flushGroup();
        currentGroupKey = key;
      }
      currentGroup.add(match);
    }
    flushGroup();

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
      child: const Row(
        children: [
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

  Widget _standingRowCard(
    Map<String, dynamic> row,
    int index, {
    required bool qualified,
  }) {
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
    final Color accentColor = qualified
        ? const Color(0xFF16A34A)
        : isTop1
            ? const Color(0xFFF59E0B)
            : isTop2
                ? const Color(0xFF64748B)
                : isTop3
                    ? const Color(0xFFB45309)
                    : const Color(0xFF7C3AED);

    final Color bgColor = qualified
        ? const Color(0xFFE8F9EF)
        : isTop1
            ? const Color(0xFFFFF7D6)
            : isTop2
                ? const Color(0xFFEFF4FF)
                : isTop3
                    ? const Color(0xFFFFF1E6)
                    : Colors.white;

    final String rankText = qualified
        ? 'Q'
        : isTop1
            ? '🥇'
            : isTop2
                ? '🥈'
                : isTop3
                    ? '🥉'
                    : '${index + 1}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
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
                  fontSize: 15,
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

  Widget _buildTableSection({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> standingsDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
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

    final top4 = filteredRows
        .take(4)
        .map((e) => _teamKey((e['teamName'] ?? '').toString()))
        .toSet();
    final leagueMatches =
        matches.where((m) => _stageOf(m.data()) == 'league').toList();
    final leagueCompleted = leagueMatches.isNotEmpty &&
        leagueMatches.every((m) => _isCompletedMatch(m.data()));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        _buildTableHeader(),
        const SizedBox(height: 12),
        ...filteredRows.asMap().entries.map(
              (entry) => _standingRowCard(
                entry.value,
                entry.key,
                qualified: leagueCompleted &&
                    top4.contains(_teamKey((entry.value['teamName'] ?? '').toString())),
              ),
            ),
      ],
    );
  }

  Widget _buildTeamsSection({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
  }) {
    final teams = <Map<String, dynamic>>[];
    final seen = <String>{};

    for (final doc in participants) {
      final data = doc.data();
      final teamName = _teamNameFromParticipant(data);
      final key = _teamKey(teamName);
      if (seen.contains(key)) continue;
      seen.add(key);

      teams.add({
        'teamName': teamName,
        'logoUrl': _teamLogoFromParticipant(data),
      });
    }

    final filtered = teams.where((team) {
      if (_searchQuery.isEmpty) return true;
      return (team['teamName'] as String).toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'No teams found',
          style: TextStyle(
            color: _inkSoft,
            fontSize: 16,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final team = filtered[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: (index == 0
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF7C3AED))
                  .withOpacity(0.16),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: (index == 0
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF7C3AED))
                      .withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: index == 0
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF7C3AED),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _teamAvatar(team['logoUrl'] as String),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  team['teamName'] as String,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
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
          final query = value.toLowerCase().trim();
          if (_searchQuery == query) return;
          setState(() {
            _searchQuery = query;
          });
          Future.microtask(() {
            if (mounted && !_searchFocusNode.hasFocus) {
              _searchFocusNode.requestFocus();
            }
          });
        },
      ),
    );
  }

  Widget _infoStrip({
    required int teamCount,
    required int matchCount,
    required String stageText,
    required bool tournamentCompleted,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFEFF7FF),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _sky.withOpacity(0.16)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _chip('Teams: $teamCount', _sky.withOpacity(0.12), _ink),
            _chip('Matches: $matchCount', _lavender.withOpacity(0.20), _ink),
            _chip(
              tournamentCompleted ? 'Completed' : stageText,
              const Color(0xFFE0F2FE),
              _ink,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChampionBanner(String winnerTeam) {
    return _winnerBanner(
      winnerTeam,
      subtitle: 'TOURNAMENT CHAMPION 🏆',
    );
  }

  Widget _buildStageBanner(String text) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.70),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _sky.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded, color: _sky),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reconcileHybridProgress(
    DocumentSnapshot<Map<String, dynamic>> tournamentSnapshot,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
    List<Map<String, dynamic>> standingsRows,
  ) async {
    if (_autoAdvanceInProgress || !mounted) return;

    final tournamentData = tournamentSnapshot.data() ?? <String, dynamic>{};
    final tournamentStatus =
        (tournamentData['status'] ?? 'upcoming').toString().toLowerCase();
    final matchesGenerated = tournamentData['matchesGenerated'] == true;
    final playoffsGenerated = tournamentData['playoffsGenerated'] == true;
    final finalGenerated = tournamentData['finalGenerated'] == true;

    if (!matchesGenerated || matches.isEmpty) return;

    final leagueMatches =
        matches.where((m) => _stageOf(m.data()) == 'league').toList();
    final semiMatches =
        matches.where((m) => _stageOf(m.data()) == 'semi_final').toList();
    final finalMatches =
        matches.where((m) => _stageOf(m.data()) == 'final').toList();

    final allLeagueCompleted = leagueMatches.isNotEmpty &&
        leagueMatches.every((m) => _isCompletedMatch(m.data()));
    final allSemisCompleted =
        semiMatches.length >= 2 && semiMatches.every((m) => _isCompletedMatch(m.data()));
    final finalCompleted =
        finalMatches.isNotEmpty && finalMatches.every((m) => _isCompletedMatch(m.data()));

    final signature =
        '$tournamentStatus|$matchesGenerated|$playoffsGenerated|$finalGenerated|$allLeagueCompleted|$allSemisCompleted|$finalCompleted|${standingsRows.isNotEmpty ? standingsRows.first['teamName'] : ''}';
    if (_lastProgressSignature == signature) return;
    _lastProgressSignature = signature;

    _autoAdvanceInProgress = true;
    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      if (finalCompleted) {
        final finalWinner = _winnersForMatches(finalMatches).isNotEmpty
            ? _winnersForMatches(finalMatches).first
            : (finalMatches.first.data()['winnerTeam'] ?? '').toString();

        if (finalWinner.isNotEmpty && tournamentStatus != 'completed') {
          await _finalizeChampion(tournamentRef, finalWinner);
          if (!mounted) return;
          _confettiController.play();
        }
      } else if (tournamentStatus == 'completed') {
        final winner = (tournamentData['winnerTeam'] ?? '').toString().trim();
        if (winner.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _maybeCelebrateWinner(winner, true);
          });
        }
      }
    } catch (_) {
      // ignore concurrent writes
    } finally {
      _autoAdvanceInProgress = false;
    }
  }

  Future<void> _maybeCelebrateWinner(
    String? winnerTeam,
    bool tournamentCompleted,
  ) async {
    if (!tournamentCompleted || winnerTeam == null || winnerTeam.isEmpty) return;
    if (_lastCelebratedWinner == winnerTeam) return;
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
      if (seenDoc.exists) {
        _lastCelebratedWinner = winnerTeam;
        return;
      }

      _confettiController.play();
      await seenRef.set({
        'winnerTeam': winnerTeam,
        'seenAt': FieldValue.serverTimestamp(),
      });

      _lastCelebratedWinner = winnerTeam;
    } finally {
      _championConfettiCheckInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return DefaultTabController(
      length: 3,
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
                  child: CircularProgressIndicator(color: _sky),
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
              final matchesGenerated = tournamentData['matchesGenerated'] == true;
              final currentStage =
                  (tournamentData['currentStage'] ?? 'league').toString();
              final tournamentStatus =
                  (tournamentData['status'] ?? 'upcoming').toString();
              final championTeam =
                  (tournamentData['winnerTeam'] ?? '').toString().trim();
              final hasChampion =
                  tournamentStatus.toLowerCase() == 'completed' &&
                      championTeam.isNotEmpty;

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
                        .snapshots(),
                    builder: (context, matchesSnapshot) {
                      final matches = matchesSnapshot.data?.docs ?? [];
                      final sortedMatches = _sortedMatches(matches);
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

                          final leagueMatches = matches
                              .where((m) => _stageOf(m.data()) == 'league')
                              .toList();
                          final semiMatches = matches
                              .where((m) => _stageOf(m.data()) == 'semi_final')
                              .toList();
                          final finalMatches = matches
                              .where((m) => _stageOf(m.data()) == 'final')
                              .toList();

                          final allLeagueCompleted = leagueMatches.isNotEmpty &&
                              leagueMatches.every((m) => _isCompletedMatch(m.data()));
                          final allSemisCompleted = semiMatches.length >= 2 &&
                              semiMatches.every((m) => _isCompletedMatch(m.data()));
                          final finalCompleted = finalMatches.isNotEmpty &&
                              finalMatches.every((m) => _isCompletedMatch(m.data()));

                          final stageText = currentStage == 'league'
                              ? 'League Stage'
                              : currentStage == 'semi_final'
                                  ? 'Semi Finals'
                                  : currentStage == 'final'
                                      ? 'Final'
                                      : 'Tournament';

                          if (hasChampion && championTeam.isNotEmpty) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted) return;
                              _maybeCelebrateWinner(championTeam, true);
                            });
                          } else if (allLeagueCompleted ||
                              allSemisCompleted ||
                              finalCompleted) {
                            WidgetsBinding.instance.addPostFrameCallback((_) async {
                              if (!mounted) return;
                              await _reconcileHybridProgress(
                                tournamentSnapshot.data!,
                                participants,
                                sortedMatches,
                                mergedRows,
                              );
                            });
                          }

                          final canSchedule =
                              matches.isEmpty && !matchesGenerated && participants.isNotEmpty;
                          final playoffsGenerated =
                              (tournamentData['playoffsGenerated'] ?? false) == true;
                          final finalGenerated =
                              (tournamentData['finalGenerated'] ?? false) == true;
                          final canGenerateSemiFinals =
                              isHost &&
                              allLeagueCompleted &&
                              !hasChampion &&
                              !playoffsGenerated;
                          final canGenerateFinal =
                              isHost &&
                              allSemisCompleted &&
                              !hasChampion &&
                              !finalGenerated;
                          final showSemiNotice =
                              allLeagueCompleted && !playoffsGenerated && !hasChampion;
                          final showFinalNotice =
                              allSemisCompleted && !finalGenerated && !hasChampion;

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
                                        'Hybrid Stats',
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
                                    if (hasChampion && championTeam.isNotEmpty)
                                      SliverToBoxAdapter(
                                        child: _buildChampionBanner(championTeam),
                                      ),
                                    if (showSemiNotice)
                                      SliverToBoxAdapter(
                                        child: _buildStageBanner(
                                          'League phase completed. Host can now generate semi finals.',
                                        ),
                                      ),
                                    if (showFinalNotice)
                                      SliverToBoxAdapter(
                                        child: _buildStageBanner(
                                          'Semi finals completed. Host can now generate the final.',
                                        ),
                                      ),
                                    if (isHost && canSchedule)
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
                                    if (canGenerateSemiFinals)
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
                                              onPressed: _isBusy
                                                  ? null
                                                  : () async {
                                                      await _generateSemiFinals(
                                                        standingsRows: mergedRows,
                                                        matches: matches,
                                                      );
                                                    },
                                              icon: const Icon(Icons.emoji_events_rounded),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: _lavender,
                                                foregroundColor: _ink,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                              label: _isBusy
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
                                                      'Generate Semi Finals',
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (canGenerateFinal)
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
                                              onPressed: _isBusy
                                                  ? null
                                                  : () async {
                                                      await _generateFinal(
                                                        matches: matches,
                                                      );
                                                    },
                                              icon: const Icon(Icons.emoji_events_outlined),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: _sky,
                                                foregroundColor: _ink,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                              label: _isBusy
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
                                                      'Generate Final',
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SliverToBoxAdapter(child: SizedBox(height: 8)),
                                    SliverToBoxAdapter(
                                      child: _infoStrip(
                                        teamCount: participants.length,
                                        matchCount: matches.length,
                                        stageText: stageText,
                                        tournamentCompleted: hasChampion,
                                      ),
                                    ),
                                    const SliverToBoxAdapter(child: SizedBox(height: 10)),
                                    SliverPersistentHeader(
                                      pinned: true,
                                      delegate: _TabBarHeaderDelegate(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.white.withOpacity(0.95),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border: Border.all(
                                              color: _sky.withOpacity(0.14),
                                            ),
                                          ),
                                          child: const TabBar(
                                            indicatorColor: Color(0xFF38BDF8),
                                            labelColor: Color(0xFF17324B),
                                            unselectedLabelColor:
                                                Color(0xFF7C3AED),
                                            tabs: [
                                              Tab(text: 'Matches'),
                                              Tab(text: 'Table'),
                                              Tab(text: 'Teams'),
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
                                      matches: sortedMatches,
                                      participants: participants,
                                      teamLogos: teamLogos,
                                      isHost: isHost,
                                      currentUserId: currentUserId,
                                    ),
                                    _buildTableSection(
                                      participants: participants,
                                      standingsDocs: standingsDocs,
                                      matches: matches,
                                    ),
                                    _buildTeamsSection(
                                      participants: participants,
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
