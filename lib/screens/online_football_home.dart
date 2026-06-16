import 'package:appdemo/knockout_online/online_knockout_stats_page.dart';
import 'package:appdemo/roundrobin_online/OnlineHybridTournamentStatsPage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'create_online_tournament_screen.dart';
import 'online_league_stats_page.dart';
import 'online_tournament_detail_screen.dart';

class OnlineFootballPage extends StatefulWidget {
  const OnlineFootballPage({super.key});

  @override
  State<OnlineFootballPage> createState() => _OnlineFootballPageState();
}

class _OnlineFootballPageState extends State<OnlineFootballPage> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'All';

  static const Color _bg1 = Color(0xFF020617);
  static const Color _bg2 = Color(0xFF0B1D1B);
  static const Color _bg3 = Color(0xFF0F172A);

  static const Color _sky = Color(0xFF67E8F9);
  static const Color _skyDark = Color(0xFF22D3EE);
  static const Color _lavender = Color(0xFFC4B5FD);
  static const Color _lavenderSoft = Color(0xFFE9D5FF);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _statusOf(Map<String, dynamic> data) {
    return (data['status'] ?? 'upcoming').toString().trim().toLowerCase();
  }

  String _visibilityOf(Map<String, dynamic> data) {
    return (data['visibility'] ?? 'Public').toString().trim();
  }

  String _typeOf(Map<String, dynamic> data) {
    return (data['type'] ?? '').toString().trim();
  }

  String _searchText() => _searchController.text.trim().toLowerCase();

  bool _matchesSearch(Map<String, dynamic> data) {
    final query = _searchText();
    if (query.isEmpty) return true;

    final name = (data['name'] ?? '').toString().toLowerCase();
    final type = (data['type'] ?? '').toString().toLowerCase();
    final status = (data['status'] ?? '').toString().toLowerCase();
    final visibility = (data['visibility'] ?? '').toString().toLowerCase();
    final prize =
        (data['prize'] ?? data['prizePool'] ?? '').toString().toLowerCase();

    return name.contains(query) ||
        type.contains(query) ||
        status.contains(query) ||
        visibility.contains(query) ||
        prize.contains(query);
  }

  bool _matchesFilter(Map<String, dynamic> data) {
    final status = _statusOf(data);
    switch (_selectedFilter) {
      case 'Live':
        return status == 'live' || status == 'ongoing';
      case 'Upcoming':
        return status == 'upcoming';
      case 'Completed':
        return status == 'completed';
      default:
        return true;
    }
  }

  int _safeInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value.toString().replaceAll(RegExp(r'[^0-9]'), '')) ??
        0;
  }

  int _currentPlayers(Map<String, dynamic> data) {
    return _safeInt(
      data['currentPlayers'] ??
          data['joinedTeams'] ??
          data['registeredTeams'] ??
          data['participantsCount'] ??
          data['teamsJoined'],
    );
  }

  int _maxPlayers(Map<String, dynamic> data) {
    return _safeInt(
      data['maxPlayers'] ??
          data['teamCount'] ??
          data['totalTeams'] ??
          data['maxTeams'] ??
          data['teamsCount'],
    );
  }

  String _prizeText(Map<String, dynamic> data) {
    final prize = data['prize'] ??
        data['prizePool'] ??
        data['winnerPrize'] ??
        data['reward'];
    final text = prize?.toString().trim() ?? '';
    if (text.isEmpty) return 'Prize: -';
    if (text.startsWith('₹') || text.toLowerCase().contains('prize')) {
      return text;
    }
    return 'Prize: ₹$text';
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'live':
      case 'ongoing':
        return Colors.redAccent;
      case 'completed':
        return Colors.grey;
      default:
        return _skyDark;
    }
  }

  void _openDetail(BuildContext context, String docId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OnlineTournamentDetailScreen(docId: docId),
      ),
    );
  }

  void _openStats(BuildContext context, String docId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OnlineLeagueStatsPage(tournamentId: docId),
      ),
    );
  }

 void _openBasedOnStatus(
  BuildContext context,
  String docId,
  Map<String, dynamic> data,
) {
  final status = _statusOf(data);
  final type = _typeOf(data).toLowerCase();

  final isStarted = status == 'ongoing' || status == 'live';

  if (isStarted) {
    // LEAGUE
    if (type == 'league') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineLeagueStatsPage(
            tournamentId: docId,
          ),
        ),
      );
      return;
    }

    // KNOCKOUT
    if (type == 'knockout' || type == 'knock out') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineKnockoutStatsPage(
            tournamentId: docId,
          ),
        ),
      );
      return;
    }

    // ROUND ROBIN / HYBRID
    if (type == 'round robin' ||
        type == 'hybrid' ||
        type == 'Round Robin') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineHybridTournamentStatsPage(
            tournamentId: docId,
          ),
        ),
      );
      return;
    }
  }

  // Default
  _openDetail(context, docId);
}

  Future<void> _showCodeDialog(
    BuildContext context,
    Map<String, dynamic> data,
    String docId,
  ) async {
    final TextEditingController codeController = TextEditingController();
    final expectedCode =
        (data['privateCode'] ?? '').toString().trim().toUpperCase();

    if (expectedCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Private password not found')),
      );
      return;
    }

    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF111827),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Enter Tournament Password',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: codeController,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              LengthLimitingTextInputFormatter(6),
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              _UpperCaseTextFormatter(),
            ],
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Enter password',
              hintStyle: TextStyle(color: Colors.grey.shade400),
              filled: true,
              fillColor: const Color(0xFF1F2937),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _sky),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(
                'Cancel',
                style: TextStyle(color: Colors.grey.shade300),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                final entered = codeController.text.trim().toUpperCase();

                if (entered == expectedCode) {
                  final currentUserId = FirebaseAuth.instance.currentUser?.uid;

                  if (currentUserId != null) {
                    await FirebaseFirestore.instance
                        .collection('online_tournaments')
                        .doc(docId)
                        .collection('access_users')
                        .doc(currentUserId)
                        .set({
                      'unlockedAt': FieldValue.serverTimestamp(),
                    }, SetOptions(merge: true));
                  }

                  Navigator.pop(dialogContext);
                  _openBasedOnStatus(context, docId, data);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invalid password')),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _skyDark,
                foregroundColor: Colors.black,
              ),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleTournamentTap(
    BuildContext context,
    Map<String, dynamic> data,
    String docId,
  ) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final creatorId = (data['creatorId'] ?? '').toString();
    final visibility = _visibilityOf(data);

    final isCreator = currentUserId != null && currentUserId == creatorId;

    if (isCreator) {
      _openBasedOnStatus(context, docId, data);
      return;
    }

    if (visibility.toLowerCase() != 'private') {
      _openBasedOnStatus(context, docId, data);
      return;
    }

    if (currentUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first')),
      );
      return;
    }

    final tournamentRef = FirebaseFirestore.instance
        .collection('online_tournaments')
        .doc(docId);

    final participantDoc = await tournamentRef
        .collection('participants')
        .doc(currentUserId)
        .get();

    if (participantDoc.exists) {
      _openBasedOnStatus(context, docId, data);
      return;
    }

    final accessDoc = await tournamentRef
        .collection('access_users')
        .doc(currentUserId)
        .get();

    if (accessDoc.exists) {
      _openBasedOnStatus(context, docId, data);
      return;
    }

    await _showCodeDialog(context, data, docId);
  }

  Widget _buildAvatar(String imageUrl) {
    if (imageUrl.isNotEmpty) {
      return CircleAvatar(
        radius: 28,
        backgroundColor: const Color(0xFF0F172A),
        backgroundImage: NetworkImage(imageUrl),
      );
    }

    return CircleAvatar(
      radius: 28,
      backgroundColor: const Color(0xFF0F172A),
      child: Icon(
        Icons.sports_soccer_rounded,
        color: Colors.grey.shade400,
      ),
    );
  }

  Widget _sectionCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(14),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0F172A).withOpacity(0.95),
            const Color(0xFF111827).withOpacity(0.98),
            const Color(0xFF312E81).withOpacity(0.20),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _topHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Online Football',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      Shadow(blurRadius: 8, color: Colors.black54),
                    ],
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _sky.withOpacity(0.18),
                      _lavender.withOpacity(0.18),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _sky.withOpacity(0.25),
                  ),
                ),
                child: const Text(
                  'PES / eFootball',
                  style: TextStyle(
                    color: _sky,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Browse all tournaments. Private ones stay locked until the password is entered once.',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade300,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchAndFilterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search tournaments, type, status, prize...',
              hintStyle: TextStyle(color: Colors.grey.shade400),
              prefixIcon:
                  Icon(Icons.search_rounded, color: Colors.grey.shade400),
              suffixIcon: _searchController.text.trim().isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      icon:
                          Icon(Icons.clear_rounded, color: Colors.grey.shade400),
                    ),
              filled: true,
              fillColor: const Color(0xFF0F172A).withOpacity(0.95),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: _skyDark.withOpacity(0.6)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('All'),
                const SizedBox(width: 8),
                _filterChip('Live'),
                const SizedBox(width: 8),
                _filterChip('Upcoming'),
                const SizedBox(width: 8),
                _filterChip('Completed'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label) {
    final selected = _selectedFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? _skyDark.withOpacity(0.16)
              : Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? _skyDark.withOpacity(0.35)
                : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? _sky : Colors.grey.shade300,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _tournamentCardWithLiveCount(
    BuildContext context, {
    required Map<String, dynamic> data,
    required String docId,
    required bool isCreator,
    required String visibility,
    required String imageUrl,
    required int index,
  }) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(docId)
          .collection('participants')
          .snapshots(),
      builder: (context, participantSnapshot) {
        final joinedCount =
            participantSnapshot.data?.docs.length ?? _currentPlayers(data);

        return _tournamentCard(
          context,
          data: data,
          docId: docId,
          isCreator: isCreator,
          visibility: visibility,
          imageUrl: imageUrl,
          index: index,
          joinedCount: joinedCount,
        );
      },
    );
  }

  Widget _tournamentCard(
    BuildContext context, {
    required Map<String, dynamic> data,
    required String docId,
    required bool isCreator,
    required String visibility,
    required String imageUrl,
    required int index,
    required int joinedCount,
  }) {
    final rawStatus = _statusOf(data);
    final statusColor = _statusColor(rawStatus);
    final maxPlayers = _maxPlayers(data);
    final progressValue = maxPlayers > 0
        ? (joinedCount / maxPlayers).clamp(0.0, 1.0).toDouble()
        : 0.0;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.98, end: 1.0),
      duration: Duration(milliseconds: 220 + (index % 8) * 20),
      curve: Curves.easeOutBack,
      builder: (context, value, child) {
        return Transform.scale(scale: value, child: child);
      },
      child: InkWell(
        onTap: () => _handleTournamentTap(context, data, docId),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF0F172A).withOpacity(0.92),
                const Color(0xFF111827).withOpacity(0.96),
                const Color(0xFF052E2B).withOpacity(0.28),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: visibility.toLowerCase() == 'private'
                  ? _lavender.withOpacity(0.18)
                  : _sky.withOpacity(0.12),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    _buildAvatar(imageUrl),
                    if (rawStatus == 'live' || rawStatus == 'ongoing')
                      const _LivePulseDot(),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              (data['name'] ?? 'Online Tournament').toString(),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (isCreator)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF22C55E).withOpacity(0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'YOU',
                                style: TextStyle(
                                  color: Color(0xFF86EFAC),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          if (visibility.toLowerCase() == 'private')
                            const Icon(
                              Icons.lock_rounded,
                              color: Color(0xFFF87171),
                              size: 20,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Type: ${data['type'] ?? '-'}',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade300,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Teams: ${data['teamCount'] ?? '-'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Starts: ${data['startDate'] ?? '-'}  ${data['startTime'] ?? ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _prizeText(data),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade300,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progressValue,
                          minHeight: 7,
                          backgroundColor: Colors.white.withOpacity(0.07),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            statusColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$joinedCount / $maxPlayers teams',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: visibility.toLowerCase() == 'private'
                            ? _lavender.withOpacity(0.12)
                            : _sky.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: visibility.toLowerCase() == 'private'
                              ? _lavender.withOpacity(0.18)
                              : _sky.withOpacity(0.18),
                        ),
                      ),
                      child: Text(
                        visibility,
                        style: TextStyle(
                          color: visibility.toLowerCase() == 'private'
                              ? _lavenderSoft
                              : _sky,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        rawStatus.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 22,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bgGlow(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color,
            blurRadius: 80,
            spreadRadius: 20,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_bg1, _bg2, _bg3],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -80,
              right: -60,
              child: _bgGlow(const Color(0xFF22D3EE).withOpacity(0.14), 220),
            ),
            Positioned(
              bottom: -100,
              left: -80,
              child: _bgGlow(const Color(0xFFC4B5FD).withOpacity(0.12), 260),
            ),
            SafeArea(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('online_tournaments')
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: _skyDark,
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return ListView(
                      children: [
                        const SizedBox(height: 120),
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: _sectionCard(
                            child: Text(
                              'Something went wrong while loading tournaments.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.grey.shade300,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: _skyDark,
                      ),
                    );
                  }

                  final docs = snapshot.data!.docs;

                  final visibleDocs = docs.where((doc) {
                    final data = doc.data();
                    return _matchesSearch(data) && _matchesFilter(data);
                  }).toList();

                  final liveTournaments = visibleDocs.where((doc) {
                    final status = _statusOf(doc.data());
                    return status == 'live' || status == 'ongoing';
                  }).toList();

                  final upcomingTournaments = visibleDocs.where((doc) {
                    final status = _statusOf(doc.data());
                    return status == 'upcoming';
                  }).toList();

                  final completedTournaments = visibleDocs.where((doc) {
                    final status = _statusOf(doc.data());
                    return status == 'completed';
                  }).toList();

                  final hasAnyVisible = liveTournaments.isNotEmpty ||
                      upcomingTournaments.isNotEmpty ||
                      completedTournaments.isNotEmpty;

                  return ListView(
                    padding: const EdgeInsets.only(bottom: 110),
                    children: [
                      const SizedBox(height: 12),
                      _topHeader(),
                      _searchAndFilterBar(),
                      const SizedBox(height: 8),
                      if (!hasAnyVisible)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: _sectionCard(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.emoji_events_outlined,
                                  size: 58,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'No tournaments found',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Try a different search or filter.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.grey.shade300,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else ...[
                        if (liveTournaments.isNotEmpty) ...[
                          _sectionTitle('LIVE NOW', Colors.redAccent),
                          ...liveTournaments.asMap().entries.map(
                            (entry) {
                              final index = entry.key;
                              final doc = entry.value;
                              final data = doc.data();

                              final imageUrl =
                                  data['imageUrl']?.toString().trim() ?? '';
                              final visibility = _visibilityOf(data);
                              final creatorId =
                                  (data['creatorId'] ?? '').toString();
                              final isCreator = currentUserId != null &&
                                  currentUserId == creatorId;

                              return _tournamentCardWithLiveCount(
                                context,
                                data: data,
                                docId: doc.id,
                                isCreator: isCreator,
                                visibility: visibility,
                                imageUrl: imageUrl,
                                index: index,
                              );
                            },
                          ),
                        ],
                        if (upcomingTournaments.isNotEmpty) ...[
                          _sectionTitle('UPCOMING', _skyDark),
                          ...upcomingTournaments.asMap().entries.map(
                            (entry) {
                              final index = entry.key;
                              final doc = entry.value;
                              final data = doc.data();

                              final imageUrl =
                                  data['imageUrl']?.toString().trim() ?? '';
                              final visibility = _visibilityOf(data);
                              final creatorId =
                                  (data['creatorId'] ?? '').toString();
                              final isCreator = currentUserId != null &&
                                  currentUserId == creatorId;

                              return _tournamentCardWithLiveCount(
                                context,
                                data: data,
                                docId: doc.id,
                                isCreator: isCreator,
                                visibility: visibility,
                                imageUrl: imageUrl,
                                index: index,
                              );
                            },
                          ),
                        ],
                        if (completedTournaments.isNotEmpty) ...[
                          _sectionTitle('COMPLETED', Colors.grey),
                          ...completedTournaments.asMap().entries.map(
                            (entry) {
                              final index = entry.key;
                              final doc = entry.value;
                              final data = doc.data();

                              final imageUrl =
                                  data['imageUrl']?.toString().trim() ?? '';
                              final visibility = _visibilityOf(data);
                              final creatorId =
                                  (data['creatorId'] ?? '').toString();
                              final isCreator = currentUserId != null &&
                                  currentUserId == creatorId;

                              return Opacity(
                                opacity: 0.82,
                                child: _tournamentCardWithLiveCount(
                                  context,
                                  data: data,
                                  docId: doc.id,
                                  isCreator: isCreator,
                                  visibility: visibility,
                                  imageUrl: imageUrl,
                                  index: index,
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        color: const Color(0xFF0B1220),
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: _PressScaleButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CreateOnlineTournamentScreen(),
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_skyDark, _lavender],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: _skyDark.withOpacity(0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_circle_outline, color: Colors.black),
                      SizedBox(width: 10),
                      Text(
                        'CREATE ONLINE TOURNAMENT',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PressScaleButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;

  const _PressScaleButton({
    required this.onPressed,
    required this.child,
  });

  @override
  State<_PressScaleButton> createState() => _PressScaleButtonState();
}

class _PressScaleButtonState extends State<_PressScaleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown:
          widget.onPressed == null ? null : (_) => setState(() => _pressed = true),
      onTapCancel:
          widget.onPressed == null ? null : () => setState(() => _pressed = false),
      onTapUp:
          widget.onPressed == null ? null : (_) => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
      composing: TextRange.empty,
    );
  }
}

class _LivePulseDot extends StatelessWidget {
  const _LivePulseDot();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.7, end: 1.1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      builder: (context, value, child) {
        return Transform.scale(
          scale: value,
          child: child,
        );
      },
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: Colors.redAccent,
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withOpacity(0.7),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.redAccent.withOpacity(0.45),
              blurRadius: 10,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}