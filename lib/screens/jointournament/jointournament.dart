import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

class JoinTournamentScreen extends StatefulWidget {
  final Map<String, dynamic> tournamentData;
  final String docId;

  const JoinTournamentScreen({
    super.key,
    required this.tournamentData,
    required this.docId,
  });

  @override
  State<JoinTournamentScreen> createState() => _JoinTournamentScreenState();
}

class _JoinTournamentScreenState extends State<JoinTournamentScreen> {
  final teamNameController = TextEditingController();
  File? teamLogoFile;
  Uint8List? teamLogoBytes;
  bool isJoining = false;
  bool isFull = false;

  late final int totalPlayers;
  late final int teamsRequired;
  late final List<TextEditingController> playerNameControllers;
  late final List<TextEditingController> dobControllers;

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);
  static const Color _success = Color(0xFF00E676);

  @override
  void initState() {
    super.initState();

    teamsRequired = widget.tournamentData['teamsRequired'] as int? ?? 0;

    final onFieldRaw = widget.tournamentData['playersOnGround'] ?? 0;
    final subsRaw = widget.tournamentData['substitutes'] ?? 0;
    final onField = onFieldRaw is int ? onFieldRaw : int.tryParse('$onFieldRaw') ?? 0;
    final subs = subsRaw is int ? subsRaw : int.tryParse('$subsRaw') ?? 0;
    totalPlayers = onField + subs;

    playerNameControllers =
        List.generate(totalPlayers, (_) => TextEditingController());
    dobControllers = List.generate(totalPlayers, (_) => TextEditingController());

    _checkTeamLimit();
  }

  Future<void> _checkTeamLimit() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('joinedTeams')
          .get();

      if (!mounted) return;
      setState(() {
        isFull = snap.docs.length >= teamsRequired;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isFull = false;
      });
    }
  }

  @override
  void dispose() {
    teamNameController.dispose();
    for (final c in playerNameControllers) {
      c.dispose();
    }
    for (final c in dobControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pickLogo() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return;

    final file = File(image.path);
    final bytes = await image.readAsBytes();

    if (!mounted) return;
    setState(() {
      teamLogoFile = file;
      teamLogoBytes = bytes;
    });
  }

  Future<void> _pickDob(int index) async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(2005),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: _accent,
              surface: _card,
              onSurface: Colors.white,
            ),
            dialogBackgroundColor: _card,
          ),
          child: child!,
        );
      },
    );

    if (date != null) {
      dobControllers[index].text = '${date.day}-${date.month}-${date.year}';
    }
  }

  Future<void> _joinTournament() async {
    final name = teamNameController.text.trim();
    final playersComplete = playerNameControllers.every((c) => c.text.trim().isNotEmpty) &&
        dobControllers.every((d) => d.text.trim().isNotEmpty);

    if (name.isEmpty || !playersComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in the team name and all player details.'),
        ),
      );
      return;
    }

    setState(() => isJoining = true);

    try {
      final players = List.generate(totalPlayers, (i) {
        return {
          'name': playerNameControllers[i].text.trim(),
          'dob': dobControllers[i].text.trim(),
        };
      });

      final teamData = <String, dynamic>{
        'teamName': name,
        'players': players,
        'joinedAt': FieldValue.serverTimestamp(),
        'joinedBy': FirebaseAuth.instance.currentUser?.uid,
      };

      if (teamLogoFile != null) {
        final ref = FirebaseStorage.instance.ref('teamLogos/${widget.docId}_$name');
        final uploadTask = ref.putFile(teamLogoFile!);
        final snap = await uploadTask;
        final url = await snap.ref.getDownloadURL();
        teamData['logo'] = url;
      }

      await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('joinedTeams')
          .add(teamData);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Joined successfully!')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to join: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => isJoining = false);
      }
    }
  }

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.montserrat(color: Colors.white70),
      prefixIcon: Icon(icon, color: _accent),
      filled: true,
      fillColor: const Color(0xFF0F1A2A),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        borderSide: BorderSide(color: _accent, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.98),
            const Color(0xFF0B1624).withOpacity(0.98),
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
                      _accent.withOpacity(0.35),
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
    );
  }

  Widget _playerCard(int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withOpacity(0.04),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PLAYER ${index + 1}',
            style: GoogleFonts.montserrat(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: _gold,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: playerNameControllers[index],
            style: GoogleFonts.montserrat(color: Colors.white),
            decoration: _inputStyle('Player ${index + 1} Name', Icons.person),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => _pickDob(index),
            child: AbsorbPointer(
              child: TextFormField(
                controller: dobControllers[index],
                style: GoogleFonts.montserrat(color: Colors.white),
                decoration: _inputStyle('Player DOB', Icons.cake),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerImage(String imageUrl) {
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

  ImageProvider _imageProvider(String imageUrl) {
    if (imageUrl.isEmpty) return const AssetImage('assets/pic.jpg');
    if (imageUrl.startsWith('assets/')) return AssetImage(imageUrl);
    return CachedNetworkImageProvider(imageUrl);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.tournamentData['name'] ?? 'Tournament';
    final location = [
      (widget.tournamentData['district'] ?? '').toString(),
      (widget.tournamentData['state'] ?? '').toString(),
    ].where((e) => e.trim().isNotEmpty).join(', ');
    final imageUrl = (widget.tournamentData['imageUrl'] ?? '').toString();
    final isPrivate = widget.tournamentData['isPrivate'] == true;
    final entryFee = (widget.tournamentData['entryFee'] ?? '').toString();
    final winnerPrize = (widget.tournamentData['winnerPrize'] ?? '').toString();
    final runnerPrize = (widget.tournamentData['runnerPrize'] ?? '').toString();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Join Tournament',
          style: GoogleFonts.montserrat(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              _bg,
              Color(0xFF091625),
              _bg,
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -50,
              right: -60,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withOpacity(0.14),
                      blurRadius: 80,
                      spreadRadius: 18,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: -50,
              bottom: 120,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: _gold.withOpacity(0.08),
                      blurRadius: 80,
                      spreadRadius: 18,
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: double.infinity,
                      height: 220,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: Colors.white.withOpacity(0.08)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.28),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _headerImage(imageUrl),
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
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _accent.withOpacity(0.16),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: _accent.withOpacity(0.22),
                                      ),
                                    ),
                                    child: Text(
                                      isPrivate ? 'PRIVATE TOURNAMENT' : 'JOIN THE COMPETITION',
                                      style: GoogleFonts.montserrat(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ).animate().fadeIn(duration: 500.ms).slideY(
                                        begin: 0.10,
                                        end: 0,
                                        duration: 500.ms,
                                      ),
                                  const SizedBox(height: 14),
                                  Text(
                                    '$title',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.bebasNeue(
                                      fontSize: 38,
                                      height: 0.95,
                                      letterSpacing: 1.6,
                                      color: Colors.white,
                                      shadows: [
                                        Shadow(
                                          color: _accent.withOpacity(0.28),
                                          blurRadius: 14,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                  ).animate().fadeIn(duration: 600.ms).slideY(
                                        begin: 0.14,
                                        end: 0,
                                        duration: 600.ms,
                                        curve: Curves.easeOutCubic,
                                      ),
                                  const SizedBox(height: 8),
                                  Text(
                                    location.isEmpty
                                        ? 'Register your club and enter the tournament.'
                                        : location,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.montserrat(
                                      fontSize: 13.2,
                                      height: 1.45,
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ).animate().fadeIn(duration: 650.ms).slideY(
                                        begin: 0.10,
                                        end: 0,
                                        duration: 650.ms,
                                      ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    _sectionCard(
                      title: 'Team Info',
                      subtitle: 'Start with your club identity',
                      icon: Icons.shield,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: teamNameController,
                            style: GoogleFonts.montserrat(color: Colors.white),
                            decoration: _inputStyle('Team Name', Icons.badge),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.image),
                              label: const Text('Select Team Logo (optional)'),
                              onPressed: pickLogo,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0F1A2A),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(
                                    color: Colors.white.withOpacity(0.08),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (teamLogoBytes != null) ...[
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.memory(
                                teamLogoBytes!,
                                height: 140,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ] else if (teamLogoFile != null) ...[
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.file(
                                teamLogoFile!,
                                height: 140,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    _sectionCard(
                      title: 'Squad Registration',
                      subtitle: 'Enter all player names and dates of birth',
                      icon: Icons.groups_rounded,
                      child: ListView.builder(
                        itemCount: totalPlayers,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemBuilder: (ctx, i) => _playerCard(i),
                      ),
                    ),

                    _sectionCard(
                      title: 'Prize & Entry',
                      subtitle: 'Quick look at tournament rewards',
                      icon: Icons.workspace_premium_outlined,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth > 520;
                          final items = [
                            _JoinInfoTile(
                              icon: Icons.payments_outlined,
                              label: 'Entry Fee',
                              value: entryFee.isEmpty ? '-' : entryFee,
                            ),
                            _JoinInfoTile(
                              icon: Icons.emoji_events_outlined,
                              label: 'Winner Prize',
                              value: winnerPrize.isEmpty ? '-' : winnerPrize,
                            ),
                            _JoinInfoTile(
                              icon: Icons.workspace_premium,
                              label: 'Runner-Up Prize',
                              value: runnerPrize.isEmpty ? '-' : runnerPrize,
                            ),
                          ];

                          if (wide) {
                            return Row(
                              children: [
                                Expanded(child: items[0]),
                                const SizedBox(width: 12),
                                Expanded(child: items[1]),
                                const SizedBox(width: 12),
                                Expanded(child: items[2]),
                              ],
                            );
                          }

                          return Column(
                            children: [
                              ...items.map(
                                (e) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: e,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 4),

                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton.icon(
                        icon: isJoining
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : const Icon(Icons.how_to_reg),
                        label: Text(
                          isFull
                              ? 'TEAM LIMIT REACHED'
                              : isJoining
                                  ? 'JOINING...'
                                  : 'JOIN TOURNAMENT',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.montserrat(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        onPressed: (isJoining || isFull) ? null : _joinTournament,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isFull ? Colors.grey : _gold,
                          foregroundColor: Colors.black,
                          disabledBackgroundColor: Colors.grey,
                          disabledForegroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isFull
                          ? 'Registration is closed for this tournament.'
                          : 'Make sure every player detail is correct before joining.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.montserrat(
                        fontSize: 12.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JoinInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
static const _accent = Color(0xFFFFD54F);
  const _JoinInfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _accent, size: 18),
          const SizedBox(height: 10),
          Text(
            label,
            style: GoogleFonts.montserrat(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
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
