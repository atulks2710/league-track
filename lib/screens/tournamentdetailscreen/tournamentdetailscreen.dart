import 'dart:ui';

import 'package:appdemo/real_knockout_tournament/knockoutstatsscreen.dart';
import 'package:appdemo/screens/groupstagestatsscreen/groupstagestatsscreen.dart';
import 'package:appdemo/screens/jointournament/jointournament.dart';
import 'package:appdemo/real_league/league_stats_screen.dart';
import 'package:appdemo/screens/tournamenteditscreen/tournamenteditscreen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
class TournamentDetailScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final String docId;

  const TournamentDetailScreen({
    super.key,
    required this.data,
    required this.docId,
  });

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen> {
  late Map<String, dynamic> _tournamentData;
  bool _isCreator = false;
  bool _isLoading = true;
  bool _hasJoined = false;
  int _teamsJoined = 0;
  bool _isFull = false;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);
  static const Color _success = Color(0xFF00E676);

  @override
  void initState() {
    super.initState();
    _tournamentData = widget.data;
    _setCreatorFlag();
    _loadTournamentData();
  }

  Future<void> _setCreatorFlag() async {
    final user = FirebaseAuth.instance.currentUser;
    if (!mounted) return;
    if (user != null && _tournamentData['creatorId'] == user.uid) {
      setState(() => _isCreator = true);
    }
  }

  Future<void> _loadTournamentData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final tourRef = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId);

      final snap = await tourRef.get();
      _tournamentData = snap.data() ?? {};

      final joinedSnap = await tourRef.collection('joinedTeams').get();
      _teamsJoined = joinedSnap.docs.length;

      final required = (_tournamentData['teamsRequired'] as int?) ?? 0;
      _isFull = required > 0 && _teamsJoined >= required;

      final user = FirebaseAuth.instance.currentUser;
      _isCreator = user != null && _tournamentData['creatorId'] == user.uid;

      _hasJoined = false;
      if (user != null) {
        final myJoined = await tourRef
            .collection('joinedTeams')
            .where('joinedBy', isEqualTo: user.uid)
            .limit(1)
            .get();
        _hasJoined = myJoined.docs.isNotEmpty;
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading tournament: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshAll() async {
    await _loadTournamentData();
  }

  String _text(dynamic value, [String fallback = '-']) {
    final s = (value ?? '').toString().trim();
    return s.isEmpty ? fallback : s;
  }

  String _moneyText(dynamic value) {
    final s = (value ?? '').toString().trim();
    if (s.isEmpty) return '-';
    return s.startsWith('₹') ? s : '₹$s';
  }

  @override
  Widget build(BuildContext context) {
    final format = (_tournamentData['tournamentFormat'] ?? 'Unknown').toString();
    final formatLower = format.toLowerCase();
    final teamsRequired = (_tournamentData['teamsRequired'] as int?) ?? 0;
    final location = [
      (_tournamentData['district'] ?? '').toString(),
      (_tournamentData['state'] ?? '').toString(),
    ].where((e) => e.trim().isNotEmpty).join(', ');
    final imageUrl = (_tournamentData['imageUrl'] ?? '').toString();
    final isPrivate = _tournamentData['isPrivate'] == true;
    final inviteCode = (_tournamentData['inviteCode'] ?? '').toString();
    final entryFee = _moneyText(_tournamentData['entryFee']);
    final winnerPrize = _moneyText(_tournamentData['winnerPrize']);
    final runnerPrize = _moneyText(_tournamentData['runnerPrize']);
    final minAge = _text(_tournamentData['minAge']);
    final maxAge = _text(_tournamentData['maxAge']);
    final playersOnGround = _text(_tournamentData['playersOnGround']);
    final substitutes = _text(_tournamentData['substitutes']);
    final matchTime = _text(_tournamentData['matchTime']);
    final startDate = _text(_tournamentData['startDate']);
    final endDate = _text(_tournamentData['endDate']);
    final contact = _text(_tournamentData['phone']);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: _bg,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_bg, Color(0xFF091625), _bg],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: const Center(
            child: CircularProgressIndicator(color: _accent),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.12,
                child: Image.asset(
                  'assets/ground.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          Positioned(
            top: -60,
            right: -40,
            child: _GlowBlob(color: _accent.withOpacity(0.18), size: 180),
          ),
          Positioned(
            top: 90,
            left: -50,
            child: _GlowBlob(color: _gold.withOpacity(0.12), size: 140),
          ),
          SafeArea(
            child: RefreshIndicator(
              color: _accent,
              backgroundColor: _card,
              onRefresh: _refreshAll,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverAppBar(
                    pinned: true,
                    expandedHeight: 340,
                    backgroundColor: _bg,
                    elevation: 0,
                    automaticallyImplyLeading: true,
                    foregroundColor: Colors.white,
                    flexibleSpace: FlexibleSpaceBar(
                      background: Stack(
                        fit: StackFit.expand,
                        children: [
                          _TournamentHeaderImage(imageUrl: imageUrl),
                          Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x3307111F),
                                  Color(0xAA07111F),
                                  Color(0xFF07111F),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Row(
                                  children: [
                                    _StatusChip(
                                      label: _isFull ? 'FULL' : 'OPEN',
                                      color: _isFull ? _danger : _success,
                                    ),
                                    const SizedBox(width: 10),
                                    _StatusChip(
                                      label: format.toUpperCase(),
                                      color: _statusColor(formatLower),
                                    ),
                                    const SizedBox(width: 10),
                                    if (isPrivate)
                                      _StatusChip(
                                        label: 'PRIVATE',
                                        color: _danger,
                                      ),
                                    const Spacer(),
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withOpacity(0.08),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.12),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.emoji_events_outlined,
                                        color: _gold,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _text(_tournamentData['name'], 'Tournament'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.bebasNeue(
                                    fontSize: 40,
                                    height: 0.95,
                                    letterSpacing: 1.8,
                                    color: Colors.white,
                                    shadows: [
                                      Shadow(
                                        color: _accent.withOpacity(0.28),
                                        blurRadius: 16,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                ).animate().fadeIn(duration: 500.ms).slideY(
                                      begin: 0.16,
                                      end: 0,
                                      duration: 500.ms,
                                      curve: Curves.easeOutCubic,
                                    ),
                                const SizedBox(height: 8),
                                Text(
                                  location.isEmpty
                                      ? _text(_tournamentData['location'])
                                      : location,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.montserrat(
                                    fontSize: 13.2,
                                    height: 1.45,
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ).animate().fadeIn(duration: 600.ms).slideY(
                                      begin: 0.10,
                                      end: 0,
                                      duration: 600.ms,
                                      curve: Curves.easeOutCubic,
                                    ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _HeroInfoBox(
                                        icon: Icons.groups_rounded,
                                        label: 'Teams Joined',
                                        value: '$_teamsJoined / $teamsRequired',
                                        accent: _accent,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _HeroInfoBox(
                                        icon: Icons.sports_soccer,
                                        label: 'Players',
                                        value: playersOnGround,
                                        accent: _gold,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _HeroInfoBox(
                                        icon: Icons.schedule,
                                        label: 'Match Time',
                                        value: '$matchTime min',
                                        accent: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 140),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionCard(
                            title: 'Tournament Details',
                            subtitle: 'Quick view',
                            child: GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 2.25,
                              children: [
                                _DetailTile(
                                  icon: Icons.location_on,
                                  label: 'Location',
                                  value: _text(_tournamentData['location']),
                                  iconColor: const Color(0xFFFFD54F),
                                ),
                                _DetailTile(
                                  icon: Icons.flag,
                                  label: 'State',
                                  value: _text(_tournamentData['state']),
                                  iconColor: const Color(0xFFFFC857),
                                ),
                                _DetailTile(
                                  icon: Icons.map,
                                  label: 'District',
                                  value: _text(_tournamentData['district']),
                                  iconColor: const Color(0xFFFFB74D),
                                ),
                                _DetailTile(
                                  icon: Icons.calendar_today,
                                  label: 'Start Date',
                                  value: startDate,
                                  iconColor: const Color(0xFF4DD0E1),
                                ),
                                _DetailTile(
                                  icon: Icons.calendar_month,
                                  label: 'End Date',
                                  value: endDate,
                                  iconColor: const Color(0xFF4DD0E1),
                                ),
                                _DetailTile(
                                  icon: Icons.group,
                                  label: 'Players',
                                  value: '$playersOnGround on ground',
                                  iconColor: const Color(0xFFB388FF),
                                ),
                                _DetailTile(
                                  icon: Icons.swap_horiz,
                                  label: 'Substitutes',
                                  value: substitutes,
                                  iconColor: const Color(0xFF64B5F6),
                                ),
                                _DetailTile(
                                  icon: Icons.format_list_numbered,
                                  label: 'Teams',
                                  value: '$teamsRequired',
                                  iconColor: const Color(0xFF81C784),
                                ),
                                _DetailTile(
                                  icon: Icons.cake,
                                  label: 'Age Limit',
                                  value: _text(_tournamentData['ageLimit']),
                                  iconColor: const Color(0xFFFFA657),
                                ),
                                _DetailTile(
                                  icon: Icons.phone,
                                  label: 'Contact',
                                  value: contact,
                                  iconColor: const Color(0xFFFF6E6E),
                                ),
                                _DetailTile(
                                  icon: Icons.sports,
                                  label: 'Format',
                                  value: format,
                                  iconColor: const Color(0xFF4DD0E1),
                                ),
                              ],
                            ),
                          ).animate().fadeIn(duration: 400.ms).slideY(
                                begin: 0.10,
                                end: 0,
                                duration: 400.ms,
                              ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            title: 'Prize & Privacy',
                            subtitle: 'Entry and prize info',
                            child: GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 2.25,
                              children: [
                                _DetailTile(
                                  icon: Icons.payments_outlined,
                                  label: 'Entry Fee',
                                  value: entryFee,
                                  iconColor: const Color(0xFFE573D6),
                                ),
                                _DetailTile(
                                  icon: Icons.emoji_events_outlined,
                                  label: 'Winner Prize',
                                  value: winnerPrize,
                                  iconColor: const Color(0xFFFFD54F),
                                ),
                                _DetailTile(
                                  icon: Icons.workspace_premium,
                                  label: 'Runner-Up',
                                  value: runnerPrize,
                                  iconColor: const Color(0xFF4DD0E1),
                                ),
                                _DetailTile(
                                  icon: Icons.child_care,
                                  label: 'Min Age',
                                  value: _text(minAge),
                                  iconColor: const Color(0xFF81C784),
                                ),
                                _DetailTile(
                                  icon: Icons.cake_outlined,
                                  label: 'Max Age',
                                  value: _text(maxAge),
                                  iconColor: const Color(0xFFFFA657),
                                ),
                                _DetailTile(
                                  icon: Icons.lock_outline,
                                  label: 'Privacy',
                                  value: isPrivate ? 'Private' : 'Public',
                                  iconColor: const Color(0xFFFF6E6E),
                                ),
                              ],
                            ),
                          ).animate().fadeIn(duration: 450.ms).slideY(
                                begin: 0.10,
                                end: 0,
                                duration: 450.ms,
                              ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            title: 'About Tournament',
                            subtitle: 'Description from the organizer',
                            child: Text(
                              _text(_tournamentData['about'], 'No description yet.'),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.montserrat(
                                fontSize: 13.2,
                                height: 1.5,
                                color: Colors.white.withOpacity(0.82),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ).animate().fadeIn(duration: 450.ms).slideY(
                                begin: 0.10,
                                end: 0,
                                duration: 450.ms,
                              ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            title: 'Metrics Tracked',
                            subtitle: 'Stats that will be recorded',
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: (_tournamentData['tournamentMetrics'] is Map)
                                  ? (_tournamentData['tournamentMetrics'] as Map<String, dynamic>)
                                      .entries
                                      .where((e) => e.value == true)
                                      .map((e) => _MetricChip(label: e.key))
                                      .toList()
                                  : const [],
                            ),
                          ).animate().fadeIn(duration: 500.ms).slideY(
                                begin: 0.10,
                                end: 0,
                                duration: 500.ms,
                              ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            title: 'Invite Code',
                            subtitle: 'Share this code with players to join the tournament.',
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.04),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: _accent.withOpacity(0.12),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: SelectableText(
                                      inviteCode.isEmpty ? '------' : inviteCode,
                                      style: GoogleFonts.bebasNeue(
                                        fontSize: 32,
                                        color: Colors.white,
                                        letterSpacing: 4,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Copy invite code',
                                    onPressed: inviteCode.isEmpty
                                        ? null
                                        : () async {
                                            await Clipboard.setData(
                                              ClipboardData(text: inviteCode),
                                            );
                                            if (!mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Text('Invite code copied'),
                                              ),
                                            );
                                          },
                                    icon: const Icon(Icons.copy_rounded),
                                    color: _gold,
                                  ),
                                ],
                              ),
                            ),
                          ).animate().fadeIn(duration: 500.ms).slideY(
                                begin: 0.10,
                                end: 0,
                                duration: 500.ms,
                              ),
                          if (_isCreator) ...[
                            const SizedBox(height: 16),
                            _SectionCard(
                              title: 'Organizer Actions',
                              subtitle: 'Manage your tournament',
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final editButton = _ActionButton(
                                    icon: Icons.edit,
                                    label: 'Edit',
                                    background: _gold,
                                    foreground: Colors.black,
                                    onPressed: () async {
                                      final updated = await Navigator.push<bool>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => TournamentEditScreen(
                                            docId: widget.docId,
                                            existingData: _tournamentData,
                                          ),
                                        ),
                                      );
                                      if (updated == true) {
                                        await _refreshAll();
                                      }
                                    },
                                  );
                                  final deleteButton = _ActionButton(
                                    icon: Icons.delete,
                                    label: 'Delete',
                                    background: _danger,
                                    foreground: Colors.white,
                                    onPressed: () async {
                                      final confirm = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          backgroundColor: _card,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          title: Text(
                                            'Delete Tournament',
                                            style: GoogleFonts.montserrat(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          content: Text(
                                            'Are you sure you want to delete this tournament?',
                                            style: GoogleFonts.montserrat(
                                              color: Colors.white70,
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(ctx, false),
                                              child: const Text('Cancel'),
                                            ),
                                            ElevatedButton(
                                              onPressed: () => Navigator.pop(ctx, true),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: _danger,
                                                foregroundColor: Colors.white,
                                              ),
                                              child: const Text('Delete'),
                                            ),
                                          ],
                                        ),
                                      );

                                      if (confirm == true) {
                                        await FirebaseFirestore.instance
                                            .collection('tournaments')
                                            .doc(widget.docId)
                                            .delete();

                                        if (!mounted) return;
                                        Navigator.pop(context);
                                      }
                                    },
                                  );

                                  return Column(
                                    children: [
                                      SizedBox(
                                        width: double.infinity,
                                        child: editButton,
                                      ),
                                      const SizedBox(height: 12),
                                      SizedBox(
                                        width: double.infinity,
                                        child: deleteButton,
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ).animate().fadeIn(duration: 550.ms).slideY(
                                  begin: 0.10,
                                  end: 0,
                                  duration: 550.ms,
                                ),
                          ],
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: _BottomActionPanel(
                isFull: _isFull,
                hasJoined: _hasJoined,
                onStatsPressed: () {
                  Widget target;
                  switch (formatLower) {
                    case 'knockout':
                      target = KnockoutStatsScreen(
                        tournamentData: _tournamentData,
                        docId: widget.docId,
                      );
                      break;
                    case 'league':
                    case 'roundrobin':
                      target = LeagueStatsScreen(
                        tournamentData: _tournamentData,
                        docId: widget.docId,
                      );
                      break;
                    case 'groupstage':
                      target = GroupStageStatsScreen(
                        tournamentData: _tournamentData,
                        docId: widget.docId,
                      );
                      break;
                    default:
                      target = Scaffold(
                        backgroundColor: _bg,
                        appBar: AppBar(title: const Text('Unsupported Format')),
                        body: const Center(
                          child: Text('This tournament format is not supported.'),
                        ),
                      );
                  }

                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => target),
                  );
                },
                onJoinPressed: (_isFull || _hasJoined)
                    ? null
                    : () async {
                        final didJoin = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => JoinTournamentScreen(
                              tournamentData: _tournamentData,
                              docId: widget.docId,
                            ),
                          ),
                        );

                        if (didJoin == true) {
                          await _refreshAll();
                        }
                      },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String format) {
    switch (format.toLowerCase()) {
      case 'knockout':
        return _gold;
      case 'league':
        return _accent;
      case 'groupstage':
      case 'group stage':
        return const Color(0xFF7C4DFF);
      default:
        return _accent;
    }
  }
}

class _TournamentHeaderImage extends StatelessWidget {
  final String imageUrl;

  const _TournamentHeaderImage({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final provider = _imageProvider(imageUrl);

    return DecoratedBox(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: provider,
          fit: BoxFit.cover,
        ),
      ),
      child: const SizedBox.expand(),
    );
  }

  ImageProvider _imageProvider(String url) {
    if (url.isEmpty) return const AssetImage('assets/pic.jpg');
    if (url.startsWith('assets/')) return AssetImage(url);
    return CachedNetworkImageProvider(url);
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.22)),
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
}

class _HeroInfoBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  const _HeroInfoBox({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
              Icon(icon, color: accent, size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 10.2,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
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
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  static const _accent = Color(0xFFFFD54F);

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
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
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 20,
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
                width: 4,
                height: 22,
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 28,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.montserrat(
                        fontSize: 12.2,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _DetailTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  const _DetailTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: iconColor.withOpacity(0.16)),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 10.6,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.1,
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

class _MetricChip extends StatelessWidget {
  final String label;

  const _MetricChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD54F).withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFFD54F).withOpacity(0.20)),
      ),
      child: Text(
        label,
        style: GoogleFonts.montserrat(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _BottomActionPanel extends StatelessWidget {
  final bool isFull;
  final bool hasJoined;
  final VoidCallback onStatsPressed;
  final VoidCallback? onJoinPressed;

  static const _accent = Color(0xFF00E5FF);
  static const _gold = Color(0xFFFFC107);

  const _BottomActionPanel({
    required this.isFull,
    required this.hasJoined,
    required this.onStatsPressed,
    required this.onJoinPressed,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = isFull || hasJoined;
    final joinLabel = hasJoined
        ? 'ALREADY JOINED'
        : (isFull ? 'TEAM LIMIT REACHED' : 'JOIN TOURNAMENT');

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF101C2C).withOpacity(0.92),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withOpacity(0.10)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.30),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _BottomButton(
                  label: 'VIEW STATS',
                  icon: Icons.analytics_outlined,
                  background: _accent,
                  foreground: Colors.black,
                  onPressed: onStatsPressed,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BottomButton(
                  label: joinLabel,
                  icon: Icons.how_to_reg,
                  background: disabled ? Colors.grey : _gold,
                  foreground: Colors.black,
                  onPressed: disabled ? null : onJoinPressed,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  const _BottomButton({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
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
            letterSpacing: 0.5,
          ),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: Colors.grey,
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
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
            spreadRadius: 25,
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          overflow: TextOverflow.ellipsis,
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}
