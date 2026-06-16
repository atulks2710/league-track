
import 'dart:ui';

import 'package:appdemo/screens/createtournamentscreen/create_tournament_screen.dart';
import 'package:appdemo/screens/online_football_home.dart';
import 'package:appdemo/screens/tournamentdetailscreen/tournamentdetailscreen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Homepage extends StatefulWidget {
  const Homepage({super.key});

  @override
  State<Homepage> createState() => _HomepageState();
}

class _HomepageState extends State<Homepage> {
  int _currentIndex = 0;

  late final List<Widget> _pages = [
    HomeTournamentsTab(
      onCreateTournament: _openCreateTournament,
      onShareApp: _shareApp,
      onOpenTournament: _openTournament,
    ),
    const OnlineFootballPage(),
  ];

  Future<void> _openCreateTournament() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CreateTournamentScreen(),
      ),
    );
  }

  Future<void> _shareApp() async {
    await Share.share(
      '⚽ Join Football Universe!\n\n'
      'Create tournaments, join competitions, and track football action in one premium app.\n\n'
      'Build your legacy today.',
      subject: 'Football Universe',
    );
  }

  Future<void> _openTournament(
    BuildContext context,
    Map<String, dynamic> data,
    String docId,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    final creatorId = (data['creatorId'] ?? '').toString();
    final isPrivate = data['isPrivate'] == true;
    final inviteCode = (data['inviteCode'] ?? '').toString().trim();

    if (!isPrivate) {
      _navigateToTournamentDetail(context, data, docId);
      return;
    }

    if (user != null && user.uid == creatorId) {
      _navigateToTournamentDetail(context, data, docId);
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final accessKey = 'private_access_$docId';
    final alreadyVerified = prefs.getBool(accessKey) ?? false;
    if (alreadyVerified) {
      _navigateToTournamentDetail(context, data, docId);
      return;
    }

    if (!context.mounted) return;

    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF101C2C),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: Colors.white.withOpacity(0.08)),
          ),
          title: Text(
            'Enter Invite Code',
            style: GoogleFonts.montserrat(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'This tournament is private. Enter the 6-character code from the host to continue.',
                style: GoogleFonts.montserrat(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                textCapitalization: TextCapitalization.characters,
                maxLength: 6,
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'A1B2C3',
                  hintStyle: GoogleFonts.montserrat(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF0F1A2A),
                  suffixIcon: IconButton(
                    tooltip: 'Paste',
                    onPressed: () async {
                      final clipboard = await Clipboard.getData('text/plain');
                      final text = clipboard?.text?.trim();
                      if (text != null && text.isNotEmpty) {
                        controller.text = text;
                        controller.selection = TextSelection.collapsed(
                          offset: controller.text.length,
                        );
                      }
                    },
                    icon: const Icon(Icons.paste_rounded),
                    color: Colors.white70,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                    borderSide: BorderSide(color: Color(0xFF00E5FF), width: 1.4),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final entered = controller.text.trim().toUpperCase();
                if (entered == inviteCode.toUpperCase()) {
                  Navigator.pop(dialogContext, true);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invalid invite code')),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD54F),
                foregroundColor: Colors.black,
              ),
              child: const Text('Enter'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (ok == true) {
      await prefs.setBool(accessKey, true);
      if (!context.mounted) return;
      _navigateToTournamentDetail(context, data, docId);
    }
  }

  void _navigateToTournamentDetail(
    BuildContext context,
    Map<String, dynamic> data,
    String docId,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TournamentDetailScreen(
          data: data,
          docId: docId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF07111F);
    const card = Color(0xFF101C2C);
    const accent = Color(0xFF00E5FF);

    return Scaffold(
      extendBody: true,
      backgroundColor: bg,
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                decoration: BoxDecoration(
                  color: card.withOpacity(0.88),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: accent.withOpacity(0.20)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: NavigationBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  selectedIndex: _currentIndex,
                  onDestinationSelected: (index) {
                    setState(() => _currentIndex = index);
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.sports_soccer_outlined),
                      selectedIcon: Icon(Icons.sports_soccer),
                      label: 'Online Football',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeTournamentsTab extends StatelessWidget {
  final Future<void> Function() onCreateTournament;
  final Future<void> Function() onShareApp;
  final Future<void> Function(
    BuildContext context,
    Map<String, dynamic> data,
    String docId,
  ) onOpenTournament;

  const HomeTournamentsTab({
    super.key,
    required this.onCreateTournament,
    required this.onShareApp,
    required this.onOpenTournament,
  });

  static const Color _bg = Color(0xFF07111F);
  static const Color _card = Color(0xFF101C2C);
  static const Color _card2 = Color(0xFF16253A);
  static const Color _accent = Color(0xFF00E5FF);
  static const Color _gold = Color(0xFFFFD54F);
  static const Color _danger = Color(0xFFFF1744);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('tournaments')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final loading = snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final featuredDoc = docs.isNotEmpty ? docs.first : null;

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_bg, Color(0xFF091625), Color(0xFF07111F)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Stack(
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
                child: RefreshIndicator(
                  color: _accent,
                  backgroundColor: _card,
                  onRefresh: () async {
                    await FirebaseFirestore.instance
                        .collection('tournaments')
                        .limit(1)
                        .get();
                    await Future<void>.delayed(const Duration(milliseconds: 350));
                  },
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                          child: _HeroSection(
                            accent: _accent,
                            gold: _gold,
                            danger: _danger,
                            onCreateTournament: () async {
                              await onCreateTournament();
                            },
                            onShareApp: () async {
                              await onShareApp();
                            },
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                          child: _FeaturedTournamentCard(
                            featuredDoc: featuredDoc,
                            accent: _accent,
                            gold: _gold,
                            cardColor: _card,
                            onTap: featuredDoc == null
                                ? null
                                : () {
                                    final data =
                                        featuredDoc.data() as Map<String, dynamic>;
                                    onOpenTournament(context, data, featuredDoc.id);
                                  },
                            onShare: () async {
                              await onShareApp();
                            },
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                          child: _SectionHeader(
                            title: 'Tournament Vault',
                            subtitle:
                                'Tap any tournament to open its match center.',
                            accent: _accent,
                          ),
                        ),
                      ),
                      if (loading)
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: CircularProgressIndicator(),
                          ),
                        )
                      else if (docs.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: _EmptyState(
                              accent: _accent,
                              gold: _gold,
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final doc = docs[index];
                                final data = doc.data() as Map<String, dynamic>;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: _TournamentCard(
                                    data: data,
                                    docId: doc.id,
                                    accent: _accent,
                                    gold: _gold,
                                    cardColor: _card,
                                    cardColor2: _card2,
                                    onOpen: () {
                                      onOpenTournament(context, data, doc.id);
                                    },
                                    onShare: () async {
                                      final name =
                                          (data['name'] ?? 'this tournament')
                                              .toString();
                                      await Share.share(
                                        '⚽ Check out $name on Football Universe!\n\n'
                                        'Create tournaments, join competitions, and experience football like never before.',
                                        subject: name,
                                      );
                                    },
                                  ).animate().fadeIn(
                                        delay: (40 * index).ms,
                                        duration: 480.ms,
                                      ).slideY(
                                        begin: 0.12,
                                        end: 0,
                                        delay: (40 * index).ms,
                                        duration: 480.ms,
                                        curve: Curves.easeOutCubic,
                                      ),
                                );
                              },
                              childCount: docs.length,
                            ),
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 96)),
                    ],
                  ),
                ),
              ),
              if (snapshot.hasError)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 18,
                  child: _ErrorBanner(
                    message: 'Could not load tournaments right now.',
                    accent: _accent,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroSection extends StatelessWidget {
  final Color accent;
  final Color gold;
  final Color danger;
  final Future<void> Function() onCreateTournament;
  final Future<void> Function() onShareApp;

  const _HeroSection({
    required this.accent,
    required this.gold,
    required this.danger,
    required this.onCreateTournament,
    required this.onShareApp,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final titleSize = (width * 0.12).clamp(34.0, 48.0);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF101C2C).withOpacity(0.95),
            const Color(0xFF0B1624).withOpacity(0.95),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: accent.withOpacity(0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.30),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(
              right: -40,
              top: -30,
              child: _GlowBlob(color: accent.withOpacity(0.12), size: 150),
            ),
            Positioned(
              left: -35,
              bottom: -40,
              child: _GlowBlob(color: gold.withOpacity(0.10), size: 130),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withOpacity(0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF1744),
                                shape: BoxShape.circle,
                              ),
                            ).animate(onPlay: (c) => c.repeat())
                                .fadeOut(
                                  duration: 700.ms,
                                  curve: Curves.easeInOut,
                                )
                                .then()
                                .fadeIn(duration: 700.ms),
                            const SizedBox(width: 8),
                            Text(
                              'LIVE FOOTBALL UNIVERSE',
                              style: GoogleFonts.montserrat(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      _TopHeroIconButton(
                        icon: Icons.share_outlined,
                        color: accent,
                        onTap: () async {
                          await onShareApp();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'FOOTBALL\nUNIVERSE',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.bebasNeue(
                      fontSize: titleSize,
                      height: 0.95,
                      letterSpacing: 2.0,
                      color: Colors.white,
                      shadows: [
                        Shadow(
                          color: accent.withOpacity(0.30),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ).animate().fadeIn(duration: 600.ms).slideY(
                        begin: 0.16,
                        end: 0,
                        curve: Curves.easeOutCubic,
                        duration: 650.ms,
                      ),
                  const SizedBox(height: 8),
                  Text(
                    'Build your legacy. Create tournaments. Join the competition.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.montserrat(
                      fontSize: 13.5,
                      height: 1.45,
                      color: Colors.white.withOpacity(0.82),
                      fontWeight: FontWeight.w500,
                    ),
                  ).animate().fadeIn(duration: 700.ms).slideY(
                        begin: 0.10,
                        end: 0,
                        curve: Curves.easeOutCubic,
                        duration: 700.ms,
                      ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        await onCreateTournament();
                      },
                      icon: const Icon(Icons.add_circle_outline),
                      label: Text(
                        'CREATE TOURNAMENT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.montserrat(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Tap any tournament below to enter its match center.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.montserrat(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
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

class _FeaturedTournamentCard extends StatelessWidget {
  final QueryDocumentSnapshot? featuredDoc;
  final Color accent;
  final Color gold;
  final Color cardColor;
  final VoidCallback? onTap;
  final Future<void> Function() onShare;

  const _FeaturedTournamentCard({
    required this.featuredDoc,
    required this.accent,
    required this.gold,
    required this.cardColor,
    required this.onTap,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final data = featuredDoc?.data() as Map<String, dynamic>?;
    final imageUrl = (data?['imageUrl'] ?? '').toString();
    final title = (data?['name'] ?? 'Featured Tournament').toString();
    final location = [data?['district'], data?['state']]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .map((e) => e.toString())
        .join(', ');
    final isPrivate = data?['isPrivate'] == true;
    final teamsRequired = (data?['teamsRequired'] ?? '?').toString();
    final startDate = (data?['startDate'] ?? 'Soon').toString();
    final endDate = (data?['endDate'] ?? 'Soon').toString();
    final entryFee = _formatMoney(data?['entryFee']);
    final prizePool = _totalPrizePool(data);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Container(
          height: 224,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              colors: [cardColor, const Color(0xFF0F1A2A).withOpacity(0.95)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: accent.withOpacity(0.16)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.35),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                Positioned.fill(
                  child: _TournamentImage(imageUrl: imageUrl),
                ),
                Positioned.fill(
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x6607111F),
                          Color(0xAA07111F),
                          Color(0xFF07111F),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -24,
                  top: -24,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: gold.withOpacity(0.08),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: accent.withOpacity(0.22)),
                            ),
                            child: Text(
                              'FEATURED',
                              style: GoogleFonts.montserrat(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isPrivate)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF1744).withOpacity(0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFFF1744).withOpacity(0.22),
                                ),
                              ),
                              child: Text(
                                'PRIVATE',
                                style: GoogleFonts.montserrat(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: gold.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: gold.withOpacity(0.22)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.rocket_launch, size: 14, color: Color(0xFFFFD54F)),
                                const SizedBox(width: 6),
                                Text(
                                  'OPEN',
                                  style: GoogleFonts.montserrat(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.bebasNeue(
                              fontSize: 34,
                              height: 0.95,
                              letterSpacing: 1.8,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            location.isEmpty
                                ? 'Stadium atmosphere • premium competition'
                                : location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.montserrat(
                              fontSize: 12.5,
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _TournamentInfoRow(
                            docId: featuredDoc?.id ?? '',
                            teamsRequired: teamsRequired,
                            startDate: startDate,
                            endDate: endDate,
                            entryFee: entryFee,
                            prizePool: prizePool,
                            accent: accent,
                            gold: gold,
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
      ),
    );
  }
}

class _TournamentCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final String docId;
  final Color accent;
  final Color gold;
  final Color cardColor;
  final Color cardColor2;
  final VoidCallback onOpen;
  final Future<void> Function() onShare;

  const _TournamentCard({
    required this.data,
    required this.docId,
    required this.accent,
    required this.gold,
    required this.cardColor,
    required this.cardColor2,
    required this.onOpen,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = (data['imageUrl'] ?? '').toString();
    final name = (data['name'] ?? 'Tournament').toString();
    final location = [data['district'], data['state']]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .map((e) => e.toString())
        .join(', ');
    final format = (data['tournamentFormat'] ?? 'Format').toString();
    final startDate = (data['startDate'] ?? 'Soon').toString();
    final endDate = (data['endDate'] ?? 'Soon').toString();
    final teams = (data['teamsRequired'] ?? '?').toString();
    final about = (data['about'] ?? 'Premium tournament setup.').toString();
    final isPrivate = data['isPrivate'] == true;
    final entryFee = _formatMoney(data['entryFee']);
    final prizePool = _totalPrizePool(data);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: [cardColor, cardColor2],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: accent.withOpacity(0.14)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.30),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _TournamentImage(imageUrl: imageUrl),
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x2207111F),
                              Color(0xAA07111F),
                              Color(0xFF07111F),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 14,
                        left: 14,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _statusColor(format).withOpacity(0.16),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: _statusColor(format).withOpacity(0.22),
                                ),
                              ),
                              child: Text(
                                _statusText(format),
                                style: GoogleFonts.montserrat(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                            if (isPrivate) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF1744).withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFFF1744).withOpacity(0.22),
                                  ),
                                ),
                                child: Text(
                                  'PRIVATE',
                                  style: GoogleFonts.montserrat(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Positioned(
                        right: 14,
                        top: 14,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.10),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white.withOpacity(0.10)),
                          ),
                          child: const Icon(
                            Icons.emoji_events_outlined,
                            color: Color(0xFFFFD54F),
                            size: 18,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.bebasNeue(
                                fontSize: 30,
                                height: 0.95,
                                letterSpacing: 1.4,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              location.isEmpty
                                  ? 'Premium football competition'
                                  : location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.montserrat(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TournamentInfoRow(
                        docId: docId,
                        teamsRequired: teams,
                        startDate: startDate,
                        endDate: endDate,
                        entryFee: entryFee,
                        prizePool: prizePool,
                        accent: accent,
                        gold: gold,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        about,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.montserrat(
                          fontSize: 12.5,
                          height: 1.5,
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _ActionButton(
                              label: 'VIEW MATCH CENTER',
                              icon: Icons.arrow_forward_rounded,
                              accent: accent,
                              onTap: onOpen,
                              isPrimary: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          _IconButtonChip(
                            icon: Icons.share_outlined,
                            accent: gold,
                            onTap: () async {
                              await onShare();
                            },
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
      ),
    );
  }

  Color _statusColor(String format) {
    switch (format.toLowerCase()) {
      case 'knockout':
        return gold;
      case 'league':
        return accent;
      case 'groupstage':
      case 'group stage':
        return const Color(0xFF7C4DFF);
      default:
        return accent;
    }
  }

  String _statusText(String format) {
    switch (format.toLowerCase()) {
      case 'knockout':
        return 'KNOCKOUT';
      case 'league':
        return 'LEAGUE';
      case 'groupstage':
      case 'group stage':
        return 'GROUP + KNOCKOUT';
      default:
        return 'UPCOMING';
    }
  }
}

class _TournamentInfoRow extends StatelessWidget {
  final String docId;
  final String teamsRequired;
  final String startDate;
  final String endDate;
  final String entryFee;
  final String prizePool;
  final Color accent;
  final Color gold;

  const _TournamentInfoRow({
    required this.docId,
    required this.teamsRequired,
    required this.startDate,
    required this.endDate,
    required this.entryFee,
    required this.prizePool,
    required this.accent,
    required this.gold,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: docId.isEmpty
          ? null
          : FirebaseFirestore.instance
              .collection('tournaments')
              .doc(docId)
              .collection('joinedTeams')
              .snapshots(),
      builder: (context, snapshot) {
        final joinedTeams = snapshot.data?.docs.length ?? 0;
        final joinedLabel =
            teamsRequired == '?' ? '$joinedTeams joined' : '$joinedTeams/$teamsRequired joined';

        return Row(
          children: [
            Expanded(
              flex: 1,
              child: _GlassInfoPill(
                icon: Icons.groups_rounded,
                label: 'Joined',
                value: joinedLabel,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _GlassInfoPill(
                icon: Icons.calendar_month,
                label: 'Dates',
                value: '$startDate → $endDate',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 1,
              child: _GlassInfoPill(
                icon: Icons.payments_outlined,
                label: 'Entry',
                value: entryFee,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 1,
              child: _GlassInfoPill(
                icon: Icons.emoji_events_outlined,
                label: 'Pool',
                value: prizePool,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TournamentImage extends StatelessWidget {
  final String imageUrl;

  const _TournamentImage({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final provider = _imageProvider(imageUrl);

    return DecoratedBox(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: provider,
          fit: BoxFit.cover,
          onError: (_, __) {},
        ),
      ),
      child: const SizedBox.expand(),
    );
  }

  ImageProvider _imageProvider(String url) {
    if (url.isEmpty) {
      return const AssetImage('assets/pic.jpg');
    }
    if (url.startsWith('assets/')) {
      return AssetImage(url);
    }
    return CachedNetworkImageProvider(url);
  }
}

class _GlassInfoPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _GlassInfoPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: Colors.white70),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.montserrat(
              fontSize: 11.3,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 22,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.bebasNeue(
                  fontSize: 30,
                  color: Colors.white,
                  letterSpacing: 1.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: GoogleFonts.montserrat(
            fontSize: 12.5,
            height: 1.45,
            color: Colors.white70,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final Color accent;
  final Color gold;

  const _EmptyState({required this.accent, required this.gold});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: const Color(0xFF101C2C).withOpacity(0.92),
          border: Border.all(color: accent.withOpacity(0.16)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.25),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [accent.withOpacity(0.30), gold.withOpacity(0.08)],
                ),
              ),
              child: const Icon(
                Icons.emoji_events_outlined,
                color: Colors.white,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No tournaments yet',
              style: GoogleFonts.bebasNeue(
                fontSize: 30,
                color: Colors.white,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Be the first to launch a competition and build the football universe.',
              textAlign: TextAlign.center,
              style: GoogleFonts.montserrat(
                fontSize: 12.8,
                height: 1.5,
                color: Colors.white70,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [accent.withOpacity(0.24), gold.withOpacity(0.20)],
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'CREATE THE FIRST TOURNAMENT',
                style: GoogleFonts.montserrat(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final Color accent;

  const _ErrorBanner({required this.message, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: const Color(0xFF1E2635).withOpacity(0.96),
        border: Border.all(color: accent.withOpacity(0.22)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.montserrat(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowBlob({required this.color, required this.size});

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
            spreadRadius: 30,
          ),
        ],
      ),
    );
  }
}

class _TopHeroIconButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _TopHeroIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.08),
            border: Border.all(color: color.withOpacity(0.20)),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeaturePill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withOpacity(0.10)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: Colors.white),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.montserrat(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;

  const _DetailPill({
    required this.icon,
    required this.label,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.montserrat(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
  final bool isPrimary;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onTap,
    required this.isPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.montserrat(
            fontSize: 10.8,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: isPrimary ? accent : Colors.white.withOpacity(0.10),
          foregroundColor: isPrimary ? Colors.black : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: accent.withOpacity(0.28)),
        ),
      ),
    );
  }
}

class _IconButtonChip extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  const _IconButtonChip({
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.white.withOpacity(0.08),
            border: Border.all(color: accent.withOpacity(0.20)),
          ),
          child: Icon(icon, color: accent, size: 18),
        ),
      ),
    );
  }
}

String _formatMoney(dynamic value) {
  final raw = (value ?? '').toString().trim();
  if (raw.isEmpty || raw == '-') return '-';

  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) {
    return raw.startsWith('₹') ? raw : '₹$raw';
  }

  final number = int.tryParse(digits);
  if (number == null) {
    return raw.startsWith('₹') ? raw : '₹$raw';
  }

  return '₹${NumberFormat('#,##0').format(number)}';
}

String _totalPrizePool(Map<String, dynamic>? data) {
  if (data == null) return '-';

  int parse(dynamic v) {
    final raw = (v ?? '').toString().trim();
    if (raw.isEmpty) return 0;
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  final winner = parse(data['winnerPrize']);
  final runner = parse(data['runnerPrize']);
  final sum = winner + runner;

  if (sum > 0) {
    return '₹${NumberFormat('#,##0').format(sum)}';
  }

  final fallback = data['winnerPrize'] ?? data['runnerPrize'];
  final text = (fallback ?? '').toString().trim();
  if (text.isEmpty) return '-';

  if (text.startsWith('₹')) return text;
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isNotEmpty) {
    final number = int.tryParse(digits);
    if (number != null) {
      return '₹${NumberFormat('#,##0').format(number)}';
    }
  }

  return '₹$text';
}
