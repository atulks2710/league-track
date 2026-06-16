import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

class BeautifulPointsTableScreen extends StatefulWidget {
  final String tournamentId;

  const BeautifulPointsTableScreen({
    super.key,
    required this.tournamentId,
  });

  @override
  State<BeautifulPointsTableScreen> createState() =>
      _BeautifulPointsTableScreenState();
}

class _BeautifulPointsTableScreenState extends State<BeautifulPointsTableScreen>
    with SingleTickerProviderStateMixin {
  bool _seedingDone = false;
  bool _seedError = false;

  final ScrollController _verticalController = ScrollController();
  final ScrollController _horizontalController = ScrollController();
  late final AnimationController _pulseController;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _success = Color(0xFF00E676);
  static const Color _violet = Color(0xFF7C4DFF);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
    _seedPointsTable();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _verticalController.dispose();
    _horizontalController.dispose();
    super.dispose();
  }

  Future<void> _seedPointsTable() async {
    try {
      final tournRef = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId);

      final joinedSnap = await tournRef.collection('joinedTeams').get();
      final tableRef = tournRef.collection('pointsTable');

      final batch = FirebaseFirestore.instance.batch();

      for (final teamDoc in joinedSnap.docs) {
        final teamId = teamDoc.id;
        final ptsDoc = await tableRef.doc(teamId).get();

        if (!ptsDoc.exists) {
          batch.set(tableRef.doc(teamId), {
            'teamName': teamDoc.data()['teamName'] as String? ?? 'Team',
            'matchesPlayed': 0,
            'wins': 0,
            'draws': 0,
            'losses': 0,
            'goalsFor': 0,
            'goalsAgainst': 0,
            'points': 0,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      await batch.commit();

      if (!mounted) return;
      setState(() {
        _seedingDone = true;
        _seedError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _seedingDone = true;
        _seedError = true;
      });
    }
  }

  int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  List<_TableRowData> _buildSortedRows(List<QueryDocumentSnapshot> docs) {
    final rows = <_TableRowData>[];

    for (final doc in docs) {
      final d = doc.data() as Map<String, dynamic>;
      final wins = _safeInt(d['wins']);
      final draws = _safeInt(d['draws']);
      final losses = _safeInt(d['losses']);
      final gf = _safeInt(d['goalsFor']);
      final ga = _safeInt(d['goalsAgainst']);
      final pts = _safeInt(d['points']);
      final mp = _safeInt(d['matchesPlayed']);
      final gd = gf - ga;

      rows.add(
        _TableRowData(
          teamId: doc.id,
          teamName: d['teamName'] as String? ?? 'Team',
          matchesPlayed: mp,
          wins: wins,
          draws: draws,
          losses: losses,
          goalsFor: gf,
          goalsAgainst: ga,
          goalDifference: gd,
          points: pts,
        ),
      );
    }

    rows.sort((a, b) {
      final byPoints = b.points.compareTo(a.points);
      if (byPoints != 0) return byPoints;

      final byGD = b.goalDifference.compareTo(a.goalDifference);
      if (byGD != 0) return byGD;

      final byGF = b.goalsFor.compareTo(a.goalsFor);
      if (byGF != 0) return byGF;

      final byGA = a.goalsAgainst.compareTo(b.goalsAgainst);
      if (byGA != 0) return byGA;

      return a.teamName.toLowerCase().compareTo(b.teamName.toLowerCase());
    });

    return rows;
  }

  Widget _headerCard(int rowCount) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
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
              top: -36,
              right: -36,
              child: _GlowBlob(color: _accent.withOpacity(0.12), size: 120),
            ),
            Positioned(
              left: -36,
              bottom: -36,
              child: _GlowBlob(color: _gold.withOpacity(0.10), size: 120),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => Navigator.maybePop(context),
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
                        _accent.withOpacity(0.32),
                        _accent.withOpacity(0.08),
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
                        'Points Table',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.bebasNeue(
                          fontSize: 34,
                          height: 0.95,
                          letterSpacing: 1.4,
                          color: Colors.white,
                        ),
                      ).animate().fadeIn(duration: 420.ms).slideY(
                            begin: -0.06,
                            end: 0,
                            duration: 420.ms,
                            curve: Curves.easeOutCubic,
                          ),
                      const SizedBox(height: 6),
                      Text(
                        'Standings are ready from the start and update automatically after every match.',
                        maxLines: 2,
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
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: _card.withOpacity(0.95),
            border: Border.all(color: _accent.withOpacity(0.14)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [_gold.withOpacity(0.24), Colors.transparent],
                  ),
                ),
                child: const Icon(Icons.table_chart_outlined, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 14),
              Text(
                'No teams found yet',
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The table will populate automatically once teams are joined.',
                textAlign: TextAlign.center,
                style: GoogleFonts.montserrat(
                  fontSize: 12.8,
                  height: 1.45,
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _rowColor(int index) {
    if (index == 0) return const Color(0xFF18213B);
    if (index < 4) return const Color(0xFF111C30);
    return index.isEven ? const Color(0xFF0F172A) : const Color(0xFF101B2D);
  }
static const Color _danger = Color(0xFFE57373);
  Widget _buildTable(List<_TableRowData> rows) {
    final columns = const [
      DataColumn(label: Text('#')),
      DataColumn(label: Text('Team')),
      DataColumn(label: Text('MP')),
      DataColumn(label: Text('W')),
      DataColumn(label: Text('D')),
      DataColumn(label: Text('L')),
      DataColumn(label: Text('GF')),
      DataColumn(label: Text('GA')),
      DataColumn(label: Text('GD')),
      DataColumn(label: Text('Pts')),
      
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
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
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.04),
                  border: Border(
                    bottom: BorderSide(color: Colors.white.withOpacity(0.06)),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 5,
                      height: 20,
                      decoration: BoxDecoration(
                        color: _gold,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'League standings update from 0 points too',
                        style: GoogleFonts.montserrat(
                          color: Colors.white,
                          fontSize: 12.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Scrollbar(
                  controller: _verticalController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _verticalController,
                    physics: const BouncingScrollPhysics(),
                    child: Scrollbar(
                      controller: _horizontalController,
                      thumbVisibility: true,
                      notificationPredicate: (notification) => notification.depth == 1,
                      child: SingleChildScrollView(
                        controller: _horizontalController,
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: DataTable(
                          headingRowColor: MaterialStatePropertyAll<Color>(
                            Colors.white.withOpacity(0.06),
                          ),
                          dataRowMinHeight: 56,
                          dataRowMaxHeight: 64,
                          columnSpacing: 18,
                          horizontalMargin: 16,
                          dividerThickness: 0.8,
                          headingTextStyle: GoogleFonts.montserrat(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          dataTextStyle: GoogleFonts.montserrat(
                            color: Colors.white,
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                          ),
                          columns: columns
                              .map(
                                (c) => DataColumn(
                                  label: c.label is Text
                                      ? Text(
                                          (c.label as Text).data ?? '',
                                          style: GoogleFonts.montserrat(
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                        )
                                      : c.label,
                                ),
                              )
                              .toList(),
                          rows: List.generate(rows.length, (i) {
                            final row = rows[i];
                            final isTop = i == 0;
                            final isPodium = i < 3;

                            return DataRow(
                              color: MaterialStatePropertyAll<Color?>(
                                isTop
                                    ? _gold.withOpacity(0.10)
                                    : isPodium
                                        ? _success.withOpacity(0.05)
                                        : _rowColor(i),
                              ),
                              cells: [
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isTop
                                          ? _gold.withOpacity(0.16)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: isTop
                                            ? _gold.withOpacity(0.24)
                                            : Colors.transparent,
                                      ),
                                    ),
                                    child: Text(
                                      '${i + 1}',
                                      style: GoogleFonts.montserrat(
                                        fontWeight: FontWeight.w800,
                                        color: isTop ? Colors.white : Colors.white70,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 180),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: RadialGradient(
                                              colors: [
                                                isTop ? _gold.withOpacity(0.30) : _accent.withOpacity(0.20),
                                                Colors.transparent,
                                              ],
                                            ),
                                          ),
                                          child: Icon(
                                            isTop ? Icons.emoji_events : Icons.shield_outlined,
                                            size: 16,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            row.teamName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.montserrat(
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                DataCell(Text('${row.matchesPlayed}')),
                                DataCell(Text('${row.wins}')),
                                DataCell(Text('${row.draws}')),
                                DataCell(Text('${row.losses}')),
                                DataCell(Text('${row.goalsFor}')),
                                DataCell(Text('${row.goalsAgainst}')),
                                DataCell(
                                  Text(
                                    '${row.goalDifference >= 0 ? '+' : ''}${row.goalDifference}',
                                    style: GoogleFonts.montserrat(
                                      fontWeight: FontWeight.w700,
                                      color: row.goalDifference > 0
                                          ? _success
                                          : row.goalDifference < 0
                                              ? _danger
                                              : Colors.white,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isTop
                                          ? _accent.withOpacity(0.14)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: isTop
                                            ? _accent.withOpacity(0.18)
                                            : Colors.transparent,
                                      ),
                                    ),
                                    child: Text(
                                      '${row.points}',
                                      style: GoogleFonts.montserrat(
                                        fontWeight: FontWeight.w800,
                                        color: isTop ? Colors.white : Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red.shade300,
            ),
            const SizedBox(height: 14),
            const Text(
              'Could not load standings',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Please check your Firestore connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_seedingDone) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_seedError) {
      return Scaffold(
        backgroundColor: _bg,
        body: _buildErrorState(),
      );
    }

    final pointsRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('pointsTable');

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
            right: -60,
            child: _GlowBlob(color: _accent.withOpacity(0.14), size: 180),
          ),
          Positioned(
            top: 120,
            left: -50,
            child: _GlowBlob(color: _gold.withOpacity(0.12), size: 140),
          ),
          SafeArea(
            child: StreamBuilder<QuerySnapshot>(
              stream: pointsRef.snapshots(),
              builder: (ctx, snap) {
                if (snap.hasError) {
                  return _buildErrorState();
                }

                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final rows = _buildSortedRows(snap.data!.docs);

                return Column(
                  children: [
                    _headerCard(rows.length),
                    Expanded(
                      child: rows.isEmpty ? _emptyState() : _buildTable(rows),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TableRowData {
  final String teamId;
  final String teamName;
  final int matchesPlayed;
  final int wins;
  final int draws;
  final int losses;
  final int goalsFor;
  final int goalsAgainst;
  final int goalDifference;
  final int points;

  _TableRowData({
    required this.teamId,
    required this.teamName,
    required this.matchesPlayed,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.goalDifference,
    required this.points,
  });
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
