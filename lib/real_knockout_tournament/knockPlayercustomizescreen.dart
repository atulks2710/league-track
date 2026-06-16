import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class KnockPlayerCustomizeScreen extends StatefulWidget {
  final String tournamentId;
  final String matchId;
  final String teamName;
  final String opponentTeam;

  const KnockPlayerCustomizeScreen({
    super.key,
    required this.tournamentId,
    required this.matchId,
    required this.teamName,
    required this.opponentTeam,
  });

  @override
  State<KnockPlayerCustomizeScreen> createState() =>
      _KnockPlayerCustomizeScreenState();
}

class _KnockPlayerCustomizeScreenState extends State<KnockPlayerCustomizeScreen> {
  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _success = Color(0xFF00E676);

  bool _loading = true;
  bool _saving = false;
  bool _canEdit = false;
  bool _isHost = false;
  bool _isOwner = false;

  List<String> _allPlayers = [];
  List<String> _benchPlayers = [];

  /// Free-form player positions on the pitch.
  ///
  /// Stored in Firestore as:
  /// {
  ///   "playerPositions": {
  ///      "Messi": {"x": 0.45, "y": 0.20},
  ///      "Suarez": {"x": 0.60, "y": 0.30}
  ///   }
  /// }
  Map<String, Offset> _playerPositions = {};

  late final DocumentReference<Map<String, dynamic>> _customRef;

  @override
  void initState() {
    super.initState();
    _customRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('knockoutMatches')
        .doc(widget.matchId)
        .collection('customTeams')
        .doc(widget.teamName);

    _loadTeamData();
  }

  Future<void> _loadTeamData() async {
    try {
      final currentUid = FirebaseAuth.instance.currentUser?.uid;

      final tournamentSnap = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId)
          .get();
      final tournamentData = tournamentSnap.data();
      _isHost = (tournamentData?['createdBy'] ?? '').toString() == currentUid;

      final teamSnap = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId)
          .collection('joinedTeams')
          .where('teamName', isEqualTo: widget.teamName)
          .limit(1)
          .get();

      final teamDoc = teamSnap.docs.isNotEmpty ? teamSnap.docs.first : null;
      final teamData = teamDoc?.data();
      _isOwner = (teamData?['joinedBy'] ?? '').toString() == currentUid;
      _canEdit = _isHost || _isOwner;

      final rawPlayers = teamData?['players'] as List<dynamic>? ?? [];
      final players = <String>[];
      for (final item in rawPlayers) {
        if (item is Map<String, dynamic>) {
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty) players.add(name);
        } else if (item is Map) {
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty) players.add(name);
        } else {
          final name = item.toString().trim();
          if (name.isNotEmpty) players.add(name);
        }
      }

      final savedSnap = await _customRef.get();
      final saved = savedSnap.data();

      final loadedPositions = <String, Offset>{};

      final savedMap = saved?['playerPositions'];
      if (savedMap is Map) {
        for (final entry in savedMap.entries) {
          final playerName = entry.key.toString().trim();
          final raw = entry.value;
          if (playerName.isEmpty || raw is! Map) continue;
          final x = double.tryParse((raw['x'] ?? 0).toString()) ?? 0.5;
          final y = double.tryParse((raw['y'] ?? 0).toString()) ?? 0.5;
          loadedPositions[playerName] = Offset(x.clamp(0.02, 0.98), y.clamp(0.02, 0.98));
        }
      }

      // If there is no saved layout, place players across the pitch automatically.
      if (loadedPositions.isEmpty && players.isNotEmpty) {
        loadedPositions.addAll(_generateAutoPositions(players));
      }

      _benchPlayers = players.where((p) => !loadedPositions.containsKey(p)).toList();

      if (!mounted) return;
      setState(() {
        _allPlayers = players;
        _playerPositions = loadedPositions;
        _loading = false;
      });

      // Save default layout once if nothing existed and user can edit.
      if (_canEdit && saved == null && loadedPositions.isNotEmpty) {
        await _saveLineup(silent: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Map<String, Offset> _generateAutoPositions(List<String> players) {
    final positions = <String, Offset>{};

    // Very simple auto layout. Works for 5, 7, 11 or any number of players.
    final rows = <double>[
      0.12,
      0.28,
      0.46,
      0.66,
      0.82,
    ];

    final xPattern = <double>[
      0.50,
      0.20,
      0.50,
      0.80,
      0.10,
      0.35,
      0.65,
      0.90,
      0.25,
      0.50,
      0.75,
    ];

    for (var i = 0; i < players.length; i++) {
      final x = xPattern[i % xPattern.length];
      final y = rows[min(i ~/ 3, rows.length - 1)];
      positions[players[i]] = Offset(x, y);
    }
    return positions;
  }

  Future<void> _saveLineup({bool silent = false}) async {
    if (!_canEdit) return;
    if (_saving) return;

    setState(() => _saving = true);

    try {
      final positionsMap = <String, Map<String, double>>{};
      final starters = <String>[];

      for (final entry in _playerPositions.entries) {
        final player = entry.key.trim();
        final pos = entry.value;
        if (player.isEmpty) continue;
        positionsMap[player] = {
          'x': pos.dx,
          'y': pos.dy,
        };
        starters.add(player);
      }

      await _customRef.set({
        'teamName': widget.teamName,
        'opponentTeam': widget.opponentTeam,
        'playerPositions': positionsMap,
        'starters': starters,
        'bench': _allPlayers.where((p) => !positionsMap.containsKey(p)).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lineup saved')),
        );
      }
    } catch (e) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _updatePosition(String player, Offset newPos, {bool save = true}) {
    if (!_canEdit) return;

    setState(() {
      _playerPositions[player] = Offset(
        newPos.dx.clamp(0.02, 0.98),
        newPos.dy.clamp(0.02, 0.98),
      );
      _benchPlayers = _allPlayers.where((p) => !_playerPositions.containsKey(p)).toList();
    });

    if (save) {
      _saveLineup(silent: true);
    }
  }

  void _removePlayer(String player) {
    if (!_canEdit) return;
    if (!_playerPositions.containsKey(player)) return;

    setState(() {
      _playerPositions.remove(player);
      _benchPlayers = _allPlayers.where((p) => !_playerPositions.containsKey(p)).toList();
    });

    _saveLineup(silent: true);
  }

  void _resetPositions() {
    if (!_canEdit) return;
    setState(() {
      _playerPositions = _generateAutoPositions(_allPlayers);
      _benchPlayers = _allPlayers.where((p) => !_playerPositions.containsKey(p)).toList();
    });
    _saveLineup();
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.isNotEmpty ? parts.first[0].toUpperCase() : '?';
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _headerChip({
    required String label,
    required Color color,
  }) {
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
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _benchChip(String name, {bool dragging = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: dragging ? _gold.withOpacity(0.22) : Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dragging ? _gold.withOpacity(0.35) : Colors.white.withOpacity(0.08),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: _accent.withOpacity(0.20),
            child: Text(
              _initials(name),
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            name,
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _playerChip(String name) {
    if (!_canEdit) {
      return _benchChip(name);
    }

    return Draggable<String>(
      data: name,
      feedback: Material(
        color: Colors.transparent,
        child: _benchChip(name, dragging: true),
      ),
      childWhenDragging: Opacity(
        opacity: 0.30,
        child: _benchChip(name),
      ),
      child: _benchChip(name),
    );
  }

  Widget _pitchPlayer({
    required String player,
    required Size pitchSize,
  }) {
    final pos = _playerPositions[player];
    if (pos == null) return const SizedBox.shrink();

    final left = (pitchSize.width * pos.dx).clamp(20.0, pitchSize.width - 70.0);
    final top = (pitchSize.height * pos.dy).clamp(20.0, pitchSize.height - 70.0);

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        onPanUpdate: _canEdit
            ? (details) {
                final box = context.findRenderObject() as RenderBox?;
                if (box == null) return;
                final local = box.globalToLocal(details.globalPosition);
                final size = box.size;
                final normalized = Offset(
                  local.dx / size.width,
                  local.dy / size.height,
                );
                _updatePosition(player, normalized, save: false);
              }
            : null,
        onPanEnd: _canEdit ? (_) => _saveLineup(silent: true) : null,
        onDoubleTap: _canEdit ? () => _removePlayer(player) : null,
        child: Draggable<String>(
          data: _canEdit ? player : '',
          feedback: Material(
            color: Colors.transparent,
            child: _pitchChip(player, dragging: true),
          ),
          childWhenDragging: Opacity(
            opacity: 0.25,
            child: _pitchChip(player),
          ),
          child: _pitchChip(player),
        ),
      ),
    );
  }

  Widget _pitchChip(String name, {bool dragging = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: dragging ? _gold.withOpacity(0.24) : _accent.withOpacity(0.18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dragging ? _gold.withOpacity(0.35) : _accent.withOpacity(0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.14),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: Colors.white.withOpacity(0.14),
            child: Text(
              _initials(name),
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 74,
            child: Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _benchSection() {
    return _sectionCard(
      title: 'Bench',
      subtitle: _canEdit ? 'Drag players onto the pitch' : 'Read only view',
      icon: Icons.chair_rounded,
      child: _benchPlayers.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No bench players left.',
                style: GoogleFonts.montserrat(
                  color: Colors.white70,
                  fontSize: 12.5,
                ),
              ),
            )
          : Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _benchPlayers.map(_playerChip).toList(),
            ),
    );
  }

  Widget _pitchBoard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final pitchSize = Size(constraints.maxWidth, max(520.0, constraints.maxWidth * 1.28));

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [Color(0xFF2E6B3E), Color(0xFF295D36)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(color: Colors.white.withOpacity(0.10)),
          ),
          child: SizedBox(
            height: pitchSize.height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PitchPainter(),
                  ),
                ),
                for (final player in _playerPositions.keys) _pitchPlayer(player: player, pitchSize: pitchSize),
                if (_playerPositions.isEmpty)
                  Center(
                    child: Text(
                      'Drop players here',
                      style: GoogleFonts.montserrat(
                        color: Colors.white70,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _formationSelector() {
    final formations = const ['Free Drag', '4-3-3', '4-4-2', '4-2-3-1', '3-5-2', '5-3-2'];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final f in formations)
          GestureDetector(
            onTap: _canEdit
                ? () {
                    if (f == 'Free Drag') return;
                    setState(() => _playerPositions = _generateAutoPositions(_allPlayers));
                    _saveLineup(silent: true);
                  }
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Text(
                f,
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            _card.withOpacity(0.97),
            _card2.withOpacity(0.97),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 18,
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
                  color: _accent.withOpacity(0.14),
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
                        fontSize: 28,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      subtitle,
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
          child,
        ],
      ),
    );
  }

  Widget _readOnlyBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, color: _gold, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Read only mode',
              style: GoogleFonts.montserrat(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.teamName,
          style: GoogleFonts.bebasNeue(
            fontSize: 30,
            letterSpacing: 1.2,
          ),
        ),
        actions: _canEdit
            ? [
                IconButton(
                  onPressed: _loading ? null : _resetPositions,
                  icon: const Icon(Icons.restart_alt_rounded),
                  tooltip: 'Reset',
                ),
                IconButton(
                  onPressed: _loading ? null : _saveLineup,
                  icon: const Icon(Icons.save_rounded),
                  tooltip: 'Save',
                ),
                const SizedBox(width: 4),
              ]
            : [],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _sectionCard(
                      title: 'Knock Customize',
                      subtitle: _canEdit
                          ? 'Free drag the players anywhere on the pitch'
                          : 'View only lineup',
                      icon: Icons.groups_2_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              _headerChip(
                                label: 'Team: ${widget.teamName}',
                                color: _accent,
                              ),
                              _headerChip(
                                label: 'Opponent: ${widget.opponentTeam}',
                                color: _gold,
                              ),
                              _headerChip(
                                label: 'Players: ${_allPlayers.length}',
                                color: _success,
                              ),
                              _headerChip(
                                label: _isHost
                                    ? 'Host'
                                    : _isOwner
                                        ? 'Owner'
                                        : 'Viewer',
                                color: _isHost
                                    ? _gold
                                    : _isOwner
                                        ? _accent
                                        : Colors.white54,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _formationSelector(),
                        ],
                      ),
                    ),
                    if (!_canEdit) ...[
                      _readOnlyBanner(),
                      const SizedBox(height: 16),
                    ],
                    _sectionCard(
                      title: 'Pitch',
                      subtitle: _canEdit
                          ? 'Drag players anywhere and save their exact positions'
                          : 'Pitch layout is locked for this user',
                      icon: Icons.sports_soccer_rounded,
                      child: _pitchBoard(),
                    ),
                    _benchSection(),
                    if (_canEdit) ...[
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _saving ? null : _saveLineup,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.save_rounded),
                          label: Text(
                            _saving ? 'Saving...' : 'Save Lineup',
                            style: GoogleFonts.montserrat(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _gold,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      _canEdit
                          ? 'This lineup is stored in Firestore, so host and owner can keep it in sync.'
                          : 'You can only view this lineup.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.montserrat(
                        color: Colors.white54,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.24)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final midX = size.width / 2;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        const Radius.circular(22),
      ),
      linePaint,
    );

    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      linePaint,
    );

    canvas.drawCircle(
      Offset(midX, size.height / 2),
      size.width * 0.10,
      linePaint,
    );

    final boxW = size.width * 0.46;
    final boxH = size.height * 0.18;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(midX, size.height * 0.14),
          width: boxW,
          height: boxH,
        ),
        const Radius.circular(18),
      ),
      linePaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(midX, size.height * 0.86),
          width: boxW,
          height: boxH,
        ),
        const Radius.circular(18),
      ),
      linePaint,
    );

    final goalW = size.width * 0.22;
    final goalH = size.height * 0.08;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(midX, size.height * 0.05),
          width: goalW,
          height: goalH,
        ),
        const Radius.circular(14),
      ),
      linePaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(midX, size.height * 0.95),
          width: goalW,
          height: goalH,
        ),
        const Radius.circular(14),
      ),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
