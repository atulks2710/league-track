import 'dart:math';

import 'package:appdemo/real_league/league_match_screen.dart';
import 'package:appdemo/real_league/league_player_screen.dart';
import 'package:appdemo/real_league/league_point_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

class LeagueStatsScreen extends StatefulWidget {
  final Map<String, dynamic> tournamentData;
  final String docId;

  const LeagueStatsScreen({
    super.key,
    required this.tournamentData,
    required this.docId,
  });

  @override
  State<LeagueStatsScreen> createState() => _LeagueStatsScreenState();
}

class _LeagueStatsScreenState extends State<LeagueStatsScreen>
    with SingleTickerProviderStateMixin {
  int selectedTab = 0;
  late final AnimationController _pulseController;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);

  String get _tournamentName {
    final name = widget.tournamentData['name']?.toString().trim() ?? '';
    return name.isNotEmpty ? name : 'League Stats';
  }

  int get _teamsCount {
    final value = widget.tournamentData['teamsRequired'];
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String get _subtitle {
    final teams = _teamsCount;
    return teams > 0
        ? '$teams teams • 2 league match views'
        : 'Match schedule, points table, and players';
  }

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Widget _buildSelectedTab() {
    switch (selectedTab) {
      case 0:
        return LeagueMatchScreen(
          key: const ValueKey('matches'),
          docId: widget.docId,
          tournamentData: widget.tournamentData,
        );
      case 1:
        return BeautifulPointsTableScreen(
          key: const ValueKey('points'),
          tournamentId: widget.docId,
        );
      case 2:
        return LeaguePlayersScreen(
          key: const ValueKey('players'),
          tournamentId: widget.docId,
        );
      default:
        return LeagueMatchScreen(
          key: const ValueKey('matches-default'),
          docId: widget.docId,
          tournamentData: widget.tournamentData,
        );
    }
  }

  Color _stageTint() {
    final teams = _teamsCount;
    if (teams >= 16) return _gold;
    if (teams >= 8) return _accent;
    if (teams >= 4) return _violet;
    return _success;
  }

  @override
  Widget build(BuildContext context) {
    final location = [
      (widget.tournamentData['district'] ?? '').toString(),
      (widget.tournamentData['state'] ?? '').toString(),
    ].where((e) => e.trim().isNotEmpty).join(', ');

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
            top: 120,
            left: -50,
            child: _GlowBlob(color: _gold.withOpacity(0.14), size: 140),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final contentHeight = (constraints.maxHeight * 0.72).clamp(420.0, 900.0);

                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LeagueHeader(
                          title: _tournamentName,
                          subtitle: _subtitle,
                          location: location.isEmpty ? 'League Tournament' : location,
                          teamsCount: _teamsCount,
                          accent: _stageTint(),
                          gold: _gold,
                          liveController: _pulseController,
                          onBack: () => Navigator.maybePop(context),
                        ).animate().fadeIn(duration: 420.ms).slideY(
                              begin: -0.06,
                              end: 0,
                              duration: 420.ms,
                              curve: Curves.easeOutCubic,
                            ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _TabPill(
                              label: 'Matches',
                              selected: selectedTab == 0,
                              icon: Icons.event_note_outlined,
                              onTap: () => setState(() => selectedTab = 0),
                            ),
                            const SizedBox(width: 10),
                            _TabPill(
                              label: 'Points',
                              selected: selectedTab == 1,
                              icon: Icons.table_chart_outlined,
                              onTap: () => setState(() => selectedTab = 1),
                            ),
                            const SizedBox(width: 10),
                            _TabPill(
                              label: 'Players',
                              selected: selectedTab == 2,
                              icon: Icons.groups_rounded,
                              onTap: () => setState(() => selectedTab = 2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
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
                            border: Border.all(color: Colors.white.withOpacity(0.08)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.22),
                                blurRadius: 18,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              _MiniStat(
                                icon: Icons.groups_rounded,
                                label: 'Teams',
                                value: _teamsCount > 0 ? '$_teamsCount' : '-',
                                accent: _accent,
                              ),
                              const SizedBox(width: 10),
                              _MiniStat(
                                icon: Icons.sports_soccer,
                                label: 'League',
                                value: '2',
                                accent: _gold,
                              ),
                              const SizedBox(width: 10),
                              _MiniStat(
                                icon: Icons.analytics_outlined,
                                label: 'Mode',
                                value: 'Live',
                                accent: _violet,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: contentHeight,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            child: _buildSelectedTab(),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LeagueHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String location;
  final int teamsCount;
  final Color accent;
  final Color gold;
  final AnimationController liveController;
  final VoidCallback onBack;

  const _LeagueHeader({
    required this.title,
    required this.subtitle,
    required this.location,
    required this.teamsCount,
    required this.accent,
    required this.gold,
    required this.liveController,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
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
              top: -35,
              right: -35,
              child: _GlowBlob(color: accent.withOpacity(0.12), size: 120),
            ),
            Positioned(
              left: -35,
              bottom: -35,
              child: _GlowBlob(color: gold.withOpacity(0.10), size: 120),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onBack,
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
                            accent.withOpacity(0.32),
                            accent.withOpacity(0.08),
                          ],
                        ),
                        border: Border.all(color: accent.withOpacity(0.18)),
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
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _HeaderPill(
                      icon: Icons.groups_rounded,
                      label: '$teamsCount Teams',
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    _HeaderPill(
                      icon: Icons.sports_soccer,
                      label: 'League 2',
                      color: gold,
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
                                color: accent,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: accent.withOpacity(0.28),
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
                          subtitle,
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

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [accent.withOpacity(0.22), Colors.transparent],
                ),
              ),
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: GoogleFonts.bebasNeue(
                      fontSize: 24,
                      color: Colors.white,
                      height: 0.95,
                    ),
                  ),
                  Text(
                    label,
                    style: GoogleFonts.montserrat(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;
final Color _gold = const Color(0xFFFFD54F);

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
                Icon(icon, size: 15, color: selected ?    _gold : Colors.white70),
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

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _HeaderPill({
    required this.icon,
    required this.label,
    required this.color,
  });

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