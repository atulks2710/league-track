
import 'package:appdemo/knockout_online/online_knockout_stats_page.dart';
import 'package:appdemo/roundrobin_online/OnlineHybridTournamentStatsPage.dart';
import 'package:appdemo/screens/online_league_stats_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'join_online_tournament_page.dart';

class OnlineTournamentDetailScreen extends StatelessWidget {
  final String docId;

  const OnlineTournamentDetailScreen({
    super.key,
    required this.docId,
  });

  static const Color _bg1 = Color(0xFF020617);
  static const Color _bg2 = Color(0xFF0F172A);
  static const Color _bg3 = Color(0xFF111827);
  static const Color _bg4 = Color(0xFF1E1B4B);

  static const Color _sky = Color(0xFF67E8F9);
  static const Color _skyDark = Color(0xFF38BDF8);
  static const Color _lavender = Color(0xFFC4B5FD);
  static const Color _lavenderSoft = Color(0xFFE9D5FF);

  bool _isCreator(Map<String, dynamic> data) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final creatorId = (data['creatorId'] ?? '').toString();
    return currentUserId != null && currentUserId == creatorId;
  }

  String _shortId(String value) {
    if (value.isEmpty) return '-';
    if (value.length <= 12) return value;
    return '${value.substring(0, 6)}...${value.substring(value.length - 4)}';
  }

  String _normalizeStatus(String value) {
    final v = value.trim().toLowerCase();
    if (v == 'live' || v == 'ongoing') return 'live';
    if (v == 'completed' || v == 'finished') return 'completed';
    return 'upcoming';
  }

  String _normalizeType(String value) {
    return value.trim().toLowerCase();
  }

  Color _statusBg(String status) {
    switch (status) {
      case 'live':
        return const Color(0xFFEF4444).withOpacity(0.14);
      case 'completed':
        return const Color(0xFF22C55E).withOpacity(0.14);
      default:
        return const Color(0xFF38BDF8).withOpacity(0.14);
    }
  }

  Color _statusFg(String status) {
    switch (status) {
      case 'live':
        return const Color(0xFFFCA5A5);
      case 'completed':
        return const Color(0xFF86EFAC);
      default:
        return const Color(0xFF7DD3FC);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'live':
        return 'Live 🔴';
      case 'completed':
        return 'Completed ✅';
      default:
        return 'Upcoming';
    }
  }

  String _safeText(dynamic value, [String fallback = '-']) {
    final text = (value ?? '').toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String _moneyText(dynamic value) {
    final text = (value ?? '').toString().trim();
    if (text.isEmpty) return '-';
    if (text.startsWith('₹')) return text;
    return '₹$text';
  }

  DateTime? _startDateTime(Map<String, dynamic> data) {
    final raw = data['startDateTime'];
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;

    final startDate = (data['startDate'] ?? '').toString().trim();
    final startTime = (data['startTime'] ?? '').toString().trim();

    if (startDate.isEmpty) return null;

    try {
      final parts = startDate.split('/');
      if (parts.length != 3) return null;

      final day = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final year = int.parse(parts[2]);

      int hour = 0;
      int minute = 0;

      if (startTime.isNotEmpty) {
        final timePart = startTime.split(' ');
        if (timePart.isNotEmpty) {
          final hm = timePart[0].split(':');
          if (hm.length == 2) {
            hour = int.parse(hm[0]);
            minute = int.parse(hm[1]);
          }

          if (timePart.length > 1) {
            final period = timePart[1].toUpperCase();
            if (period == 'PM' && hour != 12) hour += 12;
            if (period == 'AM' && hour == 12) hour = 0;
          }
        }
      }

      return DateTime(year, month, day, hour, minute);
    } catch (_) {
      return null;
    }
  }

  String _countdownText(DateTime? target) {
    if (target == null) return 'Registration time not set';

    final now = DateTime.now();
    if (target.isBefore(now)) return 'Tournament schedule passed';

    final diff = target.difference(now);
    if (diff.inDays > 0) return 'Starts in ${diff.inDays} day(s)';
    if (diff.inHours > 0) return 'Starts in ${diff.inHours} hour(s)';
    if (diff.inMinutes > 0) return 'Starts in ${diff.inMinutes} minute(s)';
    return 'Starting now';
  }

  Future<void> _copyPrivateCode(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final code = (data['privateCode'] ?? '').toString().trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No private password found')),
      );
      return;
    }

    await Clipboard.setData(ClipboardData(text: code));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Code copied')),
      );
    }
  }

  Future<void> _deleteTournament(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF111827),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Delete Tournament?',
            style: TextStyle(color: Colors.white),
          ),
          content: Text(
            'This action cannot be undone.',
            style: TextStyle(color: Colors.grey.shade300),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                'Cancel',
                style: TextStyle(color: Colors.grey.shade300),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF87171),
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    await FirebaseFirestore.instance
        .collection('online_tournaments')
        .doc(docId)
        .delete();

    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tournament deleted')),
      );
    }
  }

  void _openJoinPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JoinOnlineTournamentPage(tournamentId: docId),
      ),
    );
  }

  void _openStatsPage(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final type = _normalizeType((data['type'] ?? '').toString());

    if (type == 'league') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineLeagueStatsPage(tournamentId: docId),
        ),
      );
    } else if (type == 'knockout' || type == 'knock out') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineKnockoutStatsPage(tournamentId: docId),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineHybridTournamentStatsPage(tournamentId: docId),
        ),
      );
    }
  }

  Widget _heroHeader(String imageUrl, String status, String name) {
    return Container(
      height: 320,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_bg1, _bg2, _bg3],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        image: imageUrl.isNotEmpty
            ? DecorationImage(
                image: NetworkImage(imageUrl),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (imageUrl.isEmpty)
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF0B1220),
                    Color(0xFF111827),
                    Color(0xFF1E1B4B),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Center(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.05),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.08),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _skyDark.withOpacity(0.16),
                        blurRadius: 60,
                        spreadRadius: 20,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.sports_soccer_rounded,
                    size: 58,
                    color: _sky,
                  ),
                ),
              ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.black.withOpacity(0.10),
                  Colors.black.withOpacity(0.35),
                  Colors.black.withOpacity(0.82),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          Positioned(
            top: 18,
            left: 18,
            right: 18,
            child: Row(
              children: [
                _topBadge(
                  status == 'live'
                      ? 'LIVE'
                      : status == 'completed'
                          ? 'COMPLETED'
                          : 'UPCOMING',
                  status == 'live'
                      ? const Color(0xFFEF4444)
                      : status == 'completed'
                          ? const Color(0xFF22C55E)
                          : _skyDark,
                ),
                const Spacer(),
                _topBadge(name, _lavender),
              ],
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 18,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.97, end: 1.0),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutBack,
              builder: (context, value, child) {
                return Transform.scale(
                  scale: value,
                  child: child,
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            shadows: [
                              Shadow(
                                blurRadius: 8,
                                color: Colors.black54,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (status == 'live') const _LivePulseDot(),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withOpacity(0.18),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color == _lavender ? _lavenderSoft : color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color == _lavender ? _lavenderSoft : color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _sectionCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0B1220),
            const Color(0xFF111827),
            const Color(0xFF312E81).withOpacity(0.18),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 22,
          decoration: BoxDecoration(
            color: _skyDark,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(width: 10),
        Icon(icon, color: _sky, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0B1220),
            const Color(0xFF111827),
            accent.withOpacity(0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: Colors.grey.shade300,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statBox({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              color: Colors.grey.shade300,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    required Color backgroundColor,
    required Color foregroundColor,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
        ),
        label: Text(
          label,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _capacityBar({
    required int currentCount,
    required int maxTeams,
  }) {
    final double progress = maxTeams <= 0
        ? 0.0
        : (currentCount / maxTeams).clamp(0.0, 1.0).toDouble();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0B1220),
            const Color(0xFF111827),
            const Color(0xFF312E81).withOpacity(0.16),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_rounded, color: _sky),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Teams Joined',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '$currentCount / ${maxTeams == 0 ? '-' : maxTeams}',
                style: const TextStyle(
                  color: _lavenderSoft,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: const Color(0xFF1F2937),
              valueColor: const AlwaysStoppedAnimation<Color>(_skyDark),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            maxTeams == 0
                ? 'No team limit set.'
                : (currentCount >= maxTeams
                    ? 'Tournament is full.'
                    : 'Slots remaining: ${maxTeams - currentCount}'),
            style: TextStyle(
              color: Colors.grey.shade300,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _creatorCard(Map<String, dynamic> data) {
    final creatorName = _safeText(data['creatorName'], 'Creator');
    final creatorId = _safeText(data['creatorId'], '');

    return _sectionCard(
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: [_skyDark, _lavender],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              color: Colors.black,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Created by',
                  style: TextStyle(
                    color: _sky,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  creatorName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Creator ID: ${_shortId(creatorId)}',
                  style: TextStyle(
                    color: Colors.grey.shade300,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _participantsPreviewCard() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(docId)
          .collection('participants')
          .limit(6)
          .snapshots(),
      builder: (context, snapshot) {
        final participants = snapshot.data?.docs ?? [];

        return _sectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle('Participants Preview', Icons.people_alt_rounded),
              const SizedBox(height: 14),
              if (participants.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.03),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.06)),
                  ),
                  child: Text(
                    'No players joined yet. Be the first one to enter this tournament.',
                    style: TextStyle(
                      color: Colors.grey.shade300,
                      height: 1.4,
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ...participants.map((doc) {
                      final data = doc.data();
                      final name = _safeText(
                        data['name'] ??
                            data['playerName'] ??
                            data['displayName'] ??
                            data['uid'],
                        'Player',
                      );
                      return _participantChip(name);
                    }),
                    if (participants.length >= 6)
                      _participantChip('+ more', isMore: true),
                  ],
                ),
              const SizedBox(height: 12),
              Text(
                snapshot.hasData
                    ? '${participants.length} participant(s) previewed'
                    : 'Loading participants...',
                style: TextStyle(
                  color: Colors.grey.shade400,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _participantChip(String name, {bool isMore = false}) {
    final initials = isMore
        ? '+'
        : name.trim().isEmpty
            ? 'P'
            : name.trim().characters.take(1).toString().toUpperCase();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isMore
            ? Colors.white.withOpacity(0.06)
            : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isMore
              ? Colors.white.withOpacity(0.10)
              : _sky.withOpacity(0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isMore ? Colors.grey.shade700 : _skyDark.withOpacity(0.18),
            ),
            child: Center(
              child: Text(
                initials,
                style: TextStyle(
                  color: isMore ? Colors.white : _sky,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            isMore ? name : _shortName(name),
            style: TextStyle(
              color: isMore ? Colors.grey.shade300 : Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  String _shortName(String name) {
    if (name.length <= 14) return name;
    return '${name.substring(0, 11)}...';
  }

  Widget _rulesCard(Map<String, dynamic> data) {
    final rules = _safeText(
      data['rules'],
      'No rules added yet. The organizer has not shared tournament rules.',
    );

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Rules & Guidelines', Icons.rule_folder_rounded),
          const SizedBox(height: 12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            collapsedIconColor: _sky,
            iconColor: _sky,
            title: const Text(
              'View tournament rules',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.03),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: Text(
                  rules,
                  style: TextStyle(
                    color: Colors.grey.shade200,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailsGrid(Map<String, dynamic> data) {
    final status = _normalizeStatus((data['status'] ?? 'upcoming').toString());
    final dt = _startDateTime(data);

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Tournament Overview', Icons.dashboard_rounded),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.55,
            children: [
              _statBox(
                title: 'Prize Pool',
                value: _moneyText(data['prizePool']),
                icon: Icons.emoji_events_rounded,
                color: const Color(0xFFFBBF24),
              ),
              _statBox(
                title: 'Entry Fee',
                value: _moneyText(data['entryFee']),
                icon: Icons.payments_rounded,
                color: const Color(0xFF34D399),
              ),
              _statBox(
                title: 'Teams',
                value: _safeText(data['teamCount']),
                icon: Icons.groups_rounded,
                color: _skyDark,
              ),
              _statBox(
                title: 'Visibility',
                value: _safeText(data['visibility']),
                icon: Icons.visibility_rounded,
                color: _lavender,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _statBox(
                  title: 'Start',
                  value: _safeText(data['startDate']),
                  icon: Icons.calendar_month_rounded,
                  color: _sky,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statBox(
                  title: 'Time',
                  value: _safeText(data['startTime']),
                  icon: Icons.schedule_rounded,
                  color: _lavender,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _infoTile(
            icon: Icons.timer_rounded,
            title: 'Countdown',
            value: _countdownText(dt),
            accent: status == 'live' ? const Color(0xFFEF4444) : _skyDark,
          ),
        ],
      ),
    );
  }

  Widget _descriptionCard(Map<String, dynamic> data) {
    final description = _safeText(
      data['description'],
      'No description has been added for this tournament.',
    );
    final type = _safeText(data['type']);
    final visibility = _safeText(data['visibility']);
    final status = _normalizeStatus((data['status'] ?? 'upcoming').toString());
    final dt = _startDateTime(data);

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('About Tournament', Icons.sports_soccer_rounded),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(type, _skyDark),
              _chip(visibility, _lavender),
              _chip(_statusLabel(status), _statusFg(status)),
              _chip(_countdownText(dt), const Color(0xFFFBBF24)),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Text(
              description,
              style: TextStyle(
                color: Colors.grey.shade200,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroStatsRow(Map<String, dynamic> data) {
    final status = _normalizeStatus((data['status'] ?? 'upcoming').toString());
    final visibility = _safeText(data['visibility']);
    final type = _safeText(data['type']);
    final prize = _moneyText(data['prizePool']);
    final fee = _moneyText(data['entryFee']);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _chip(type, _skyDark),
        _chip(_statusLabel(status), _statusFg(status)),
        _chip(visibility, _lavender),
        _chip('Prize $prize', const Color(0xFFFBBF24)),
        _chip('Entry $fee', const Color(0xFF34D399)),
      ],
    );
  }

  Widget _bottomActionBar({
    required BuildContext context,
    required Map<String, dynamic> data,
    required bool joinDisabled,
    required bool alreadyJoined,
    required bool isFull,
  }) {
    return SafeArea(
      top: false,
      child: Container(
        color: const Color(0xFF0B1220),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: joinDisabled ? null : () => _openJoinPage(context),
                  icon: Icon(
                    alreadyJoined
                        ? Icons.check_circle
                        : isFull
                            ? Icons.lock_rounded
                            : Icons.login_rounded,
                  ),
                  label: Text(
                    alreadyJoined
                        ? 'ALREADY JOINED'
                        : isFull
                            ? 'FULL'
                            : 'JOIN TOURNAMENT',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: alreadyJoined
                        ? const Color(0xFF334155)
                        : isFull
                            ? const Color(0xFFF87171)
                            : _skyDark,
                    foregroundColor: alreadyJoined || isFull
                        ? Colors.white
                        : Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: () => _openStatsPage(context, data),
                  icon: const Icon(Icons.bar_chart_rounded),
                  label: const Text(
                    'VIEW STATS',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _skyDark,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent({
    required BuildContext context,
    required Map<String, dynamic> data,
    required String imageUrl,
    required String status,
    required String visibility,
    required bool isCreator,
    required bool alreadyJoined,
    required bool isFull,
    required int currentCount,
    required int maxTeams,
    required bool joinDisabled,
  }) {
    final creatorName = _safeText(data['creatorName'], 'Creator');
    final description = _safeText(data['description']);
    final rules = _safeText(data['rules']);

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          expandedHeight: 320,
          pinned: true,
          backgroundColor: const Color(0xFF0B1220),
          foregroundColor: Colors.white,
          title: const Text('Online Tournament'),
          flexibleSpace: FlexibleSpaceBar(
            background: _heroHeader(
              imageUrl,
              status,
              _safeText(data['name'], 'Online Tournament'),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heroStatsRow(data),
                const SizedBox(height: 14),
                _detailsGrid(data),
                const SizedBox(height: 14),
                _descriptionCard(data),
                const SizedBox(height: 14),
                _creatorCard(data),
                const SizedBox(height: 14),
                _capacityBar(
                  currentCount: currentCount,
                  maxTeams: maxTeams,
                ),
                const SizedBox(height: 14),
                _rulesCard(data),
                const SizedBox(height: 14),
                _participantsPreviewCard(),
                const SizedBox(height: 14),
                _sectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle(
                        'Tournament Actions',
                        Icons.flash_on_rounded,
                      ),
                      const SizedBox(height: 12),
                      _actionButton(
                        label: alreadyJoined
                            ? 'ALREADY JOINED'
                            : isFull
                                ? 'FULL'
                                : 'JOIN TOURNAMENT',
                        icon: alreadyJoined
                            ? Icons.check_circle
                            : isFull
                                ? Icons.lock_rounded
                                : Icons.login_rounded,
                        onTap: joinDisabled ? null : () => _openJoinPage(context),
                        backgroundColor: alreadyJoined
                            ? const Color(0xFF334155)
                            : isFull
                                ? const Color(0xFFF87171)
                                : _skyDark,
                        foregroundColor: alreadyJoined || isFull
                            ? Colors.white
                            : Colors.black,
                      ),
                      if (isCreator && visibility == 'Private') ...[
                        const SizedBox(height: 10),
                        _actionButton(
                          label: 'COPY INVITE CODE',
                          icon: Icons.copy_rounded,
                          onTap: () => _copyPrivateCode(context, data),
                          backgroundColor: const Color(0xFF1F2937),
                          foregroundColor: Colors.white,
                        ),
                      ],
                      if (isCreator) ...[
                        const SizedBox(height: 10),
                        _actionButton(
                          label: 'DELETE TOURNAMENT',
                          icon: Icons.delete_outline_rounded,
                          onTap: () => _deleteTournament(context),
                          backgroundColor: const Color(0xFFF87171),
                          foregroundColor: Colors.white,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _sectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle(
                        'Extra Features Ready',
                        Icons.auto_awesome_rounded,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Prize pool, entry fee, rules, countdown, creator info, participant preview, and a capacity bar are all shown here to make the tournament feel premium.',
                        style: TextStyle(
                          color: Colors.grey.shade300,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chip('Prize', const Color(0xFFFBBF24)),
                          _chip('Fee', const Color(0xFF34D399)),
                          _chip('Rules', _skyDark),
                          _chip('Creator', _lavender),
                          _chip('Count', const Color(0xFF60A5FA)),
                        ],
                      ),
                    ],
                  ),
                ),
                if (description.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _sectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle(
                          'Quick Notes',
                          Icons.note_alt_rounded,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          description,
                          style: TextStyle(
                            color: Colors.grey.shade300,
                            height: 1.45,
                          ),
                        ),
                        if (rules.trim().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Rules summary',
                            style: TextStyle(
                              color: _sky,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            rules,
                            style: TextStyle(
                              color: Colors.grey.shade300,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF0F172A),
                        const Color(0xFF111827),
                        const Color(0xFF312E81).withOpacity(0.16),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.08),
                    ),
                  ),
                  child: Text(
                    visibility == 'Private'
                        ? 'This is a private tournament. Only the creator can open it directly. Others must enter the password once from the tournament list.'
                        : 'This is a public tournament. Any player can open it directly from the list.',
                    style: TextStyle(
                      color: Colors.grey.shade300,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(docId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: _bg1,
            body: Center(
              child: CircularProgressIndicator(color: _skyDark),
            ),
          );
        }

        if (!snapshot.hasData || !snapshot.data!.exists) {
          return Scaffold(
            backgroundColor: _bg1,
            appBar: AppBar(
              backgroundColor: const Color(0xFF0B1220),
              foregroundColor: Colors.white,
              title: const Text('Tournament Details'),
            ),
            body: Center(
              child: Text(
                'Tournament not found',
                style: TextStyle(color: Colors.grey.shade300),
              ),
            ),
          );
        }

        final data = snapshot.data!.data() ?? <String, dynamic>{};
        final isCreator = _isCreator(data);
        final visibility = (data['visibility'] ?? 'Public').toString();
        final imageUrl = (data['imageUrl'] ?? '').toString();
        final rawStatus = (data['status'] ?? 'upcoming').toString();
        final status = _normalizeStatus(rawStatus);

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('online_tournaments')
              .doc(docId)
              .collection('participants')
              .snapshots(),
          builder: (context, participantsSnapshot) {
            final participants = participantsSnapshot.data?.docs ?? [];
            final currentCount = participants.length;
            final maxTeams = (data['teamCount'] is int)
                ? data['teamCount'] as int
                : int.tryParse((data['teamCount'] ?? '0').toString()) ?? 0;

            final participantDoc = currentUserId == null
                ? null
                : FirebaseFirestore.instance
                    .collection('online_tournaments')
                    .doc(docId)
                    .collection('participants')
                    .doc(currentUserId);

            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: participantDoc?.snapshots(),
              builder: (context, userParticipantSnapshot) {
                final alreadyJoined =
                    userParticipantSnapshot.data?.exists ?? false;
                final isFull =
                    maxTeams > 0 && currentCount >= maxTeams && !alreadyJoined;
                final joinDisabled = alreadyJoined || (isFull && !isCreator);

                return Scaffold(
                  backgroundColor: _bg1,
                  bottomNavigationBar: _bottomActionBar(
                    context: context,
                    data: data,
                    joinDisabled: joinDisabled,
                    alreadyJoined: alreadyJoined,
                    isFull: isFull,
                  ),
                  body: _buildMainContent(
                    context: context,
                    data: data,
                    imageUrl: imageUrl,
                    status: status,
                    visibility: visibility,
                    isCreator: isCreator,
                    alreadyJoined: alreadyJoined,
                    isFull: isFull,
                    currentCount: currentCount,
                    maxTeams: maxTeams,
                    joinDisabled: joinDisabled,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _LivePulseDot extends StatelessWidget {
  const _LivePulseDot();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.75, end: 1.1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      builder: (context, value, child) {
        return Transform.scale(scale: value, child: child);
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