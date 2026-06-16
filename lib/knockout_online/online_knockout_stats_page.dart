
import 'package:appdemo/knockout_online/knockout_team_details_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:confetti/confetti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';



class OnlineKnockoutStatsPage extends StatefulWidget {
  final String tournamentId;

  const OnlineKnockoutStatsPage({
    super.key,
    required this.tournamentId,
  });

  @override
  State<OnlineKnockoutStatsPage> createState() =>
      _OnlineKnockoutStatsPageState();
}

class _OnlineKnockoutStatsPageState extends State<OnlineKnockoutStatsPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _matchScrollController = ScrollController();

  late final ConfettiController _confettiController;

  String _searchQuery = '';
  bool _isBusy = false;
  bool _autoAdvanceInProgress = false;
  bool _championConfettiCheckInProgress = false;
  String? _lastAutoProgressSignature;
  String? _lastCelebratedWinner;
  int? _autoScrolledRound;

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
        ConfettiController(duration: const Duration(seconds: 4));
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
int? _optionalInt(String value) {
  final text = value.trim();
  if (text.isEmpty) return null;
  return int.tryParse(text);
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

  Widget _teamAvatar(String? logoUrl, {double radius = 13}) {
    final url = (logoUrl ?? '').trim();

    if (url.isEmpty ||
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white,
        child: Icon(
          Icons.emoji_events_rounded,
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

  String _displayScore(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '0' : text;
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

  int _matchStatusRank(Map<String, dynamic> data) {
    if (_isLiveMatch(data) || _isPendingMatch(data)) return 0;
    if (_normalizeStatus(data['status']) == 'upcoming') return 1;
    if (_isCompletedMatch(data)) return 2;
    return 1;
  }

  int _roundIndexOf(Map<String, dynamic> data) {
    final roundIndex = _toInt(data['roundIndex']);
    return roundIndex <= 0 ? 1 : roundIndex;
  }

  int _matchOrderOf(Map<String, dynamic> data) {
    final order = _toInt(data['matchOrder']);
    return order <= 0 ? 1 : order;
  }

  int _nextPowerOfTwo(int value) {
    if (value <= 1) return 1;
    var power = 1;
    while (power < value) {
      power <<= 1;
    }
    return power;
  }

  bool _isPowerOfTwo(int value) {
    return value > 0 && (value & (value - 1)) == 0;
  }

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
      final aRound = _roundIndexOf(a.data());
      final bRound = _roundIndexOf(b.data());
      if (aRound != bRound) return aRound.compareTo(bRound);

      final aOrder = _matchOrderOf(a.data());
      final bOrder = _matchOrderOf(b.data());
      if (aOrder != bOrder) return aOrder.compareTo(bOrder);

      return a.id.compareTo(b.id);
    });

    return sorted;
  }

  bool _roundIsComplete(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
    int roundIndex,
  ) {
    final roundMatches = matches
        .where((m) => _roundIndexOf(m.data()) == roundIndex)
        .toList();
    if (roundMatches.isEmpty) return false;
    return roundMatches.every((m) => _isCompletedMatch(m.data()));
  }

  List<String> _winnersForRound(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
    int roundIndex,
  ) {
    final roundMatches = matches
        .where((m) => _roundIndexOf(m.data()) == roundIndex)
        .toList()
      ..sort((a, b) {
        final aOrder = _matchOrderOf(a.data());
        final bOrder = _matchOrderOf(b.data());
        if (aOrder != bOrder) return aOrder.compareTo(bOrder);
        return a.id.compareTo(b.id);
      });

    final winners = <String>[];
    for (final doc in roundMatches) {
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

        if (homeScore > awayScore && homeTeam.isNotEmpty) {
          winners.add(homeTeam);
        } else if (awayScore > homeScore && awayTeam.isNotEmpty) {
          winners.add(awayTeam);
        }
      }
    }

    return winners;
  }

  int _currentRoundIndex(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) {
    if (matches.isEmpty) return 1;

    final grouped = <int, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    for (final doc in matches) {
      final roundIndex = _roundIndexOf(doc.data());
      grouped.putIfAbsent(roundIndex, () => []);
      grouped[roundIndex]!.add(doc);
    }

    final rounds = grouped.keys.toList()..sort();

    for (final round in rounds) {
      final roundMatches = grouped[round]!;
      final hasIncomplete = roundMatches.any((m) => !_isCompletedMatch(m.data()));
      if (hasIncomplete) return round;
    }

    return rounds.isEmpty ? 1 : rounds.last;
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

  Future<void> _openTeamDetails(String teamName) async {
    if (teamName.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KnockoutTeamDetailsPage(
          tournamentId: widget.tournamentId,
          teamName: teamName,
        ),
      ),
    );
  }

  Widget _winnerBanner(String winnerTeam) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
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
                  'TOURNAMENT CHAMPION 🏆',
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
                    fontSize: 15,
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
          onPressed: _isBusy ? null : onTap,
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

  Future<bool?> _showInvalidTeamCountDialog(
    int teamCount,
    bool allJoined,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Invalid Knockout Size',
            style: TextStyle(color: _ink),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Knockout tournaments must have team counts like 2, 4, 8, 16, 32, 64...',
                style: TextStyle(color: _inkSoft, height: 1.45),
              ),
              const SizedBox(height: 10),
              Text(
                'Current teams joined: $teamCount',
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
                    'Not all teams are joined yet. You can wait until the bracket is full.',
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
                'Close',
                style: TextStyle(color: _ink),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _scheduleInitialMatches(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    Map<String, dynamic> tournamentData,
  ) async {
    setState(() {
      _isBusy = true;
    });

    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      final teams = _uniqueTeamNamesFromParticipants(participants);

      if (teams.length < 2) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Minimum 2 teams required')),
        );
        return;
      }

      if (!_isPowerOfTwo(teams.length)) {
        await _showInvalidTeamCountDialog(
          teams.length,
          participants.length == teams.length,
        );
        return;
      }

      final matchesRef = tournamentRef.collection('matches');
      final oldMatches = await matchesRef.get();

      if (oldMatches.docs.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Matches already exist')),
        );
        return;
      }

      final bracketSize = teams.length;
      final batch = FirebaseFirestore.instance.batch();

      for (var i = 0; i < teams.length; i += 2) {
        final homeTeam = teams[i];
        final awayTeam = teams[i + 1];
        final docRef = matchesRef.doc();

        batch.set(docRef, {
          'homeTeam': homeTeam,
          'awayTeam': awayTeam,
          'teamA': homeTeam,
          'teamB': awayTeam,
          'scoreA': 0,
          'scoreB': 0,
          'status': 'upcoming',
          'winnerTeam': '',
          'roundIndex': 1,
          'matchOrder': (i ~/ 2) + 1,
          'roundLabel': _roundLabelForIndex(bracketSize, 1),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      batch.set(tournamentRef, {
        'status': 'ongoing',
        'updatedAt': FieldValue.serverTimestamp(),
        'winnerTeam': FieldValue.delete(),
        'matchesGenerated': true,
        'knockoutBracketSize': bracketSize,
        'currentRoundIndex': 1,
      }, SetOptions(merge: true));

      await batch.commit();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Knockout matches scheduled')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to schedule matches: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _createNextRound(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
    List<String> winners,
    int currentRound,
    int initialBracketSize,
  ) async {
    if (winners.isEmpty) return;

    final nextRoundIndex = currentRound + 1;
    final nextRoundLabel = _roundLabelForIndex(initialBracketSize, nextRoundIndex);

    final nextRoundExists = matches.any(
      (m) => _roundIndexOf(m.data()) == nextRoundIndex,
    );
    if (nextRoundExists) return;

    final matchesRef = tournamentRef.collection('matches');
    final batch = FirebaseFirestore.instance.batch();

    var matchOrder = 1;
    for (var i = 0; i < winners.length; i += 2) {
      final homeTeam = winners[i];
      final awayTeam = i + 1 < winners.length ? winners[i + 1] : '';
      final docRef = matchesRef.doc();

      if (awayTeam.isEmpty) {
        batch.set(docRef, {
          'homeTeam': homeTeam,
          'awayTeam': 'BYE',
          'teamA': homeTeam,
          'teamB': 'BYE',
          'scoreA': 0,
          'scoreB': 0,
          'status': 'bye',
          'winnerTeam': homeTeam,
          'roundIndex': nextRoundIndex,
          'matchOrder': matchOrder,
          'roundLabel': nextRoundLabel,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'completedAt': FieldValue.serverTimestamp(),
        });
      } else {
        batch.set(docRef, {
          'homeTeam': homeTeam,
          'awayTeam': awayTeam,
          'teamA': homeTeam,
          'teamB': awayTeam,
          'scoreA': 0,
          'scoreB': 0,
          'status': 'upcoming',
          'winnerTeam': '',
          'roundIndex': nextRoundIndex,
          'matchOrder': matchOrder,
          'roundLabel': nextRoundLabel,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      matchOrder++;
    }

    batch.set(tournamentRef, {
      'status': 'ongoing',
      'currentRoundIndex': nextRoundIndex,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await batch.commit();
  }

  Future<void> _finalizeChampion(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    String winnerTeam,
  ) async {
    await tournamentRef.set({
      'status': 'completed',
      'winnerTeam': winnerTeam,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _reconcileKnockoutProgress(
    DocumentSnapshot<Map<String, dynamic>> tournamentSnapshot,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  ) async {
    if (_autoAdvanceInProgress || !mounted) return;

    final tournamentData = tournamentSnapshot.data() ?? <String, dynamic>{};
    final matchesGenerated = tournamentData['matchesGenerated'] == true;
    if (!matchesGenerated || matches.isEmpty) return;

    final status = _normalizeStatus(tournamentData['status']);
    if (status == 'completed') {
      final winner = (tournamentData['winnerTeam'] ?? '').toString().trim();
      if (winner.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _maybeCelebrateChampion(winner, true);
          }
        });
      }
      return;
    }

    final sortedMatches = _sortedMatches(matches);
    final currentRound = _currentRoundIndex(sortedMatches);
    final roundComplete = _roundIsComplete(sortedMatches, currentRound);
    if (!roundComplete) return;

    final winners = _winnersForRound(sortedMatches, currentRound);
    if (winners.isEmpty) return;

    final signature = '$currentRound|${winners.join(',')}';
    if (_lastAutoProgressSignature == signature) return;
    _lastAutoProgressSignature = signature;

    _autoAdvanceInProgress = true;
    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      final initialBracketSize = _toInt(
        tournamentData['knockoutBracketSize'],
      ) <=
              0
          ? _nextPowerOfTwo(participants.length)
          : _toInt(tournamentData['knockoutBracketSize']);

      if (winners.length == 1) {
        await _finalizeChampion(tournamentRef, winners.first);
        if (!mounted) return;
        _confettiController.play();
        return;
      }

      await _createNextRound(
        tournamentRef,
        sortedMatches,
        winners,
        currentRound,
        initialBracketSize,
      );
    } catch (_) {
      // Prevent disruptive errors if another client updates first.
    } finally {
      _autoAdvanceInProgress = false;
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
                  'If the match ends level, penalty scores decide the winner.',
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
            onPressed: () {
              final homeScore = int.tryParse(homeController.text.trim()) ?? 0;
              final awayScore = int.tryParse(awayController.text.trim()) ?? 0;
              final penaltyHome = _optionalInt(penaltyHomeController.text);
              final penaltyAway = _optionalInt(penaltyAwayController.text);

              if (homeScore == awayScore) {
                if (penaltyHome == null || penaltyAway == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter penalty scores for a draw'),
                    ),
                  );
                  return;
                }
                if (penaltyHome == penaltyAway) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Penalty shootout must decide a winner'),
                    ),
                  );
                  return;
                }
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
  final penaltyHome = _optionalInt(penaltyHomeController.text);
  final penaltyAway = _optionalInt(penaltyAwayController.text);
  final isDraw = homeScore == awayScore;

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

  if (isDraw && winnerTeam.isEmpty) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Penalty shootout must decide a winner')),
    );
    return;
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

  if (isDraw) {
    updateData['penaltyHome'] = penaltyHome;
    updateData['penaltyAway'] = penaltyAway;
  } else {
    updateData['penaltyHome'] = FieldValue.delete();
    updateData['penaltyAway'] = FieldValue.delete();
  }

  await matchDoc.reference.set(updateData, SetOptions(merge: true));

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
              final penaltyHome = _optionalInt(penaltyHomeController.text);
              final penaltyAway = _optionalInt(penaltyAwayController.text);

              if (homeScore == awayScore) {
                if (penaltyHome == null || penaltyAway == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter penalty scores for a draw'),
                    ),
                  );
                  return;
                }
                if (penaltyHome == penaltyAway) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Penalty shootout must decide a winner'),
                    ),
                  );
                  return;
                }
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
  final penaltyHome = _optionalInt(penaltyHomeController.text);
  final penaltyAway = _optionalInt(penaltyAwayController.text);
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

  if (isDraw) {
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

  if (winnerTeam.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Penalty shootout must decide a winner')),
    );
    return;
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

  if (homeScore == awayScore) {
    updateData['penaltyHome'] = penaltyHome;
    updateData['penaltyAway'] = penaltyAway;
  } else {
    updateData['penaltyHome'] = FieldValue.delete();
    updateData['penaltyAway'] = FieldValue.delete();
  }

  await matchDoc.reference.set(updateData, SetOptions(merge: true));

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

    if (status == 'completed' || status == 'finished') {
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

  Widget _matchCard({
    required DocumentSnapshot<Map<String, dynamic>> matchDoc,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> participants,
    required Map<String, String> teamLogos,
    required bool isHost,
    required String? currentUserId,
    required int initialBracketSize,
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
    final roundIndex = _roundIndexOf(data);
    final roundLabel = _roundLabelForIndex(initialBracketSize, roundIndex);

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
                  roundLabel,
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
        Column(
  children: [

    // MAIN SCORE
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

    // PENALTY SCORE SECTION
    if (_toInt(data['scoreA']) ==
            _toInt(data['scoreB']) &&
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
    required int initialBracketSize,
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
      final roundIndex = _roundIndexOf(doc.data());
      grouped.putIfAbsent(roundIndex, () => []);
      grouped[roundIndex]!.add(doc);
    }

    final sortedRounds = grouped.keys.toList()..sort();

    final visibleRounds = <int>[];
    for (final round in sortedRounds) {
      final roundMatches = grouped[round]!;
      final visibleMatches = roundMatches.where((match) {
        final data = match.data();
        final homeTeam =
            (data['homeTeam'] ?? data['teamA'] ?? '').toString().toLowerCase();
        final awayTeam =
            (data['awayTeam'] ?? data['teamB'] ?? '').toString().toLowerCase();
        final roundLabel =
            _roundLabelForIndex(initialBracketSize, _roundIndexOf(data))
                .toLowerCase();

        if (_searchQuery.isEmpty) return true;
        return homeTeam.contains(_searchQuery) ||
            awayTeam.contains(_searchQuery) ||
            roundLabel.contains(_searchQuery);
      }).toList();

      if (visibleMatches.isNotEmpty) visibleRounds.add(round);
    }

    if (visibleRounds.isEmpty) {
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

    final dayKeys = <int, GlobalKey>{};
    final dayWidgets = <Widget>[];

    for (final round in visibleRounds) {
      final key = GlobalKey();
      dayKeys[round] = key;

      final roundMatches = grouped[round]!.where((match) {
        final data = match.data();
        final homeTeam =
            (data['homeTeam'] ?? data['teamA'] ?? '').toString().toLowerCase();
        final awayTeam =
            (data['awayTeam'] ?? data['teamB'] ?? '').toString().toLowerCase();
        final roundLabel =
            _roundLabelForIndex(initialBracketSize, _roundIndexOf(data))
                .toLowerCase();

        if (_searchQuery.isEmpty) return true;
        return homeTeam.contains(_searchQuery) ||
            awayTeam.contains(_searchQuery) ||
            roundLabel.contains(_searchQuery);
      }).toList();

      roundMatches.sort((a, b) {
        final aRank = _matchStatusRank(a.data());
        final bRank = _matchStatusRank(b.data());
        if (aRank != bRank) return aRank.compareTo(bRank);

        final aOrder = _matchOrderOf(a.data());
        final bOrder = _matchOrderOf(b.data());
        if (aOrder != bOrder) return aOrder.compareTo(bOrder);

        return a.id.compareTo(b.id);
      });

      final activeRound = _currentRoundIndex(matches);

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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _roundLabelForIndex(initialBracketSize, round),
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (round == activeRound)
                        _chip(
                          'Active',
                          _sky.withOpacity(0.14),
                          _ink,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...roundMatches.map(
                    (matchDoc) => _matchCard(
                      matchDoc: matchDoc,
                      participants: participants,
                      teamLogos: teamLogos,
                      isHost: isHost,
                      currentUserId: currentUserId,
                      initialBracketSize: initialBracketSize,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final activeDay = visibleRounds.firstWhere(
      (round) => round == _currentRoundIndex(matches),
      orElse: () => -1,
    );

    if (activeDay != -1 &&
        _autoScrolledRound != activeDay &&
        _searchQuery.isEmpty &&
        !_searchFocusNode.hasFocus) {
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
            _autoScrolledRound = activeDay;
          });
        }
      });
    }

    return ListView(
      controller: _matchScrollController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(),
      children: dayWidgets,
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.search,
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
    required int currentRoundIndex,
    required String roundLabel,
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
          border: Border.all(color: _sky.withOpacity(0.15)),
          boxShadow: [
            BoxShadow(
              color: _sky.withOpacity(0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _chip(
              'Teams: $teamCount',
              _sky.withOpacity(0.12),
              _ink,
            ),
            _chip(
              'Matches: $matchCount',
              _lavender.withOpacity(0.20),
              _ink,
            ),
            _chip(
              tournamentCompleted ? 'Completed' : 'Round $currentRoundIndex',
              const Color(0xFFE0F2FE),
              _ink,
            ),
            _chip(
              roundLabel,
              _lavenderSoft.withOpacity(0.85),
              const Color(0xFF7C3AED),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _maybeCelebrateChampion(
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
      length: 2,
      child: Scaffold(
        backgroundColor: _bg1,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: _ink),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text(
            'Knockout Stats',
            style: TextStyle(
              color: _ink,
              fontWeight: FontWeight.bold,
            ),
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
                  (tournamentData['creatorId'] ??
                          tournamentData['createdBy'] ??
                          '')
                      .toString();
              final isHost =
                  currentUserId != null && currentUserId == creatorId;
              final matchesGenerated = tournamentData['matchesGenerated'] == true;
              final tournamentStatus =
                  (tournamentData['status'] ?? 'upcoming').toString();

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
                      final initialBracketSize = _toInt(
                            tournamentData['knockoutBracketSize'],
                          ) <=
                              0
                          ? _nextPowerOfTwo(participants.length)
                          : _toInt(tournamentData['knockoutBracketSize']);

                      final currentRound = _currentRoundIndex(sortedMatches);
                      final championTeam =
                          (tournamentData['winnerTeam'] ?? '').toString().trim();

                      final hasChampion = tournamentStatus == 'completed' &&
                          championTeam.isNotEmpty;

                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        if (hasChampion) {
                          _maybeCelebrateChampion(championTeam, true);
                        }
                        _reconcileKnockoutProgress(
                          tournamentSnapshot.data!,
                          participants,
                          sortedMatches,
                        );
                      });

                      final canSchedule =
                          matches.isEmpty && !matchesGenerated && participants.isNotEmpty;
                      final currentRoundLabel =
                          _roundLabelForIndex(initialBracketSize, currentRound);

                      return Stack(
                        children: [
                          SafeArea(
                            child: NestedScrollView(
                              headerSliverBuilder:
                                  (context, innerBoxIsScrolled) {
                                return [
                                  SliverToBoxAdapter(
                                    child: _searchBar(),
                                  ),
                                  if (hasChampion && championTeam.isNotEmpty)
                                    SliverToBoxAdapter(
                                      child: _winnerBanner(championTeam),
                                    ),
                                  SliverToBoxAdapter(
                                    child: _infoStrip(
                                      teamCount: participants.length,
                                      matchCount: matches.length,
                                      currentRoundIndex: currentRound,
                                      roundLabel: currentRoundLabel,
                                      tournamentCompleted: hasChampion,
                                    ),
                                  ),
                                  const SliverToBoxAdapter(
                                    child: SizedBox(height: 10),
                                  ),
                                  if (isHost && canSchedule)
                                    SliverToBoxAdapter(
                                      child: _actionButton(
                                        label: _isBusy
                                            ? 'SCHEDULING...'
                                            : 'SCHEDULE MATCHES',
                                        icon: Icons.event_available_rounded,
                                        onTap: () => _scheduleInitialMatches(
                                          participants,
                                          tournamentData,
                                        ),
                                      ),
                                    ),
                                  if (isHost && !canSchedule && matches.isEmpty)
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            16, 0, 16, 10),
                                        child: Text(
                                          participants.length < 2
                                              ? 'Waiting for teams to join'
                                              : 'Matches can only be scheduled for a full power-of-two bracket',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: _inkSoft,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  SliverPersistentHeader(
                                    pinned: true,
                                    delegate: _TabBarSliverDelegate(
                                      TabBar(
                                        indicatorColor: _sky,
                                        labelColor: _ink,
                                        unselectedLabelColor: _inkSoft,
                                        labelStyle: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                        tabs: const [
                                          Tab(text: 'Matches'),
                                          Tab(text: 'Teams'),
                                        ],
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
                                    initialBracketSize: initialBracketSize,
                                  ),
                                  _buildTeamsSection(
                                    participants: participants,
                                  ),
                                ],
                              ),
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
          ),
        ),
      ),
    );
  }

}

class _TabBarSliverDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _TabBarSliverDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: const Color(0x00000000),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.50),
          borderRadius: BorderRadius.circular(16),
border: Border.all(
  color: const Color(0xFF38BDF8).withOpacity(0.10),
),
        ),
        child: tabBar,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabBarSliverDelegate oldDelegate) {
    return oldDelegate.tabBar != tabBar;
  }
}