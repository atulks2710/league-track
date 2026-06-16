import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:confetti/confetti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class CreateTournamentScreen extends StatefulWidget {
  const CreateTournamentScreen({super.key});

  @override
  State<CreateTournamentScreen> createState() => _CreateTournamentScreenState();
}

class _CreateTournamentScreenState extends State<CreateTournamentScreen> {
  final _formKey = GlobalKey<FormState>();
  bool isSaving = false;

  final nameController = TextEditingController();
  final locationController = TextEditingController();
  final startDateController = TextEditingController();
  final endDateController = TextEditingController();
  final playersController = TextEditingController();
  final substitutesController = TextEditingController();
  final _matchTimeCtrl = TextEditingController();
  final phoneNumberController = TextEditingController();
  final teamsController = TextEditingController();
  final ageLimitController = TextEditingController();
  final aboutController = TextEditingController();
  final entryFeeController = TextEditingController();
  final winnerPrizeController = TextEditingController();
  final runnerPrizeController = TextEditingController();
  final minAgeController = TextEditingController();
  final maxAgeController = TextEditingController();

  String? selectedState;
  String? selectedDistrict;
  String? selectedFormat;

  bool isPrivateTournament = false;
  String inviteCode = '';

  final ConfettiController _confettiController =
      ConfettiController(duration: const Duration(seconds: 2));

  final Map<String, List<String>> stateDistricts = {
    'Kerala': ['Ernakulam', 'Thrissur', 'Kottayam', 'Kozhikode'],
    'Tamil Nadu': ['Chennai', 'Madurai', 'Coimbatore'],
    'Karnataka': ['Bangalore', 'Mysore', 'Mangalore'],
  };

  final knockoutOptions = [2, 4, 8, 16, 32, 64, 128, 256];

  final Map<String, bool> matchMetrics = {
    'Fouls': false,
    'Shots': false,
    'Shots on Target': false,
    'Saves': false,
    'Possession': false,
    'Yellow Cards': false,
    'Red Cards': false,
    'Passes': false,
    'Pass Accuracy': false,
    'Offsides': false,
    'Corners': false,
  };

  final List<String> _descriptionTemplates = [
    'is a premium football showdown bringing together elite clubs for an unforgettable battle of passion, glory, and champions.',
    'is the ultimate football competition where rising stars and powerful teams compete for greatness and legendary status.',
    'creates an electrifying football atmosphere packed with intense rivalries, elite talent, and unforgettable moments.',
    'is designed for champions ready to dominate the pitch and prove themselves against the best football clubs.',
    'brings together top football talent from across the region for a high-energy tournament experience.',
    'is a next-level football event filled with competitive spirit, roaring crowds, and unforgettable action.',
    'offers a professional football tournament experience where every match matters and legends are created.',
    'is a grand football festival built for passionate players, elite clubs, and unforgettable memories.',
    'delivers intense football action with competitive teams battling for trophies, glory, and pride.',
    'is the perfect stage for football warriors to showcase skill, teamwork, and championship mentality.',
    'transforms the football experience into an epic competition featuring thrilling matches and elite gameplay.',
    'is a high-voltage football tournament where ambition, teamwork, and passion collide on the pitch.',
    'brings football communities together through exciting matches, unforgettable goals, and fierce competition.',
    'is a prestigious football championship designed for teams hungry for victory and recognition.',
    'creates the perfect arena for football excellence, tactical brilliance, and unforgettable moments.',
    'is a football spectacle packed with energy, excitement, and championship-level competition.',
    'gives talented football clubs the opportunity to compete in a premium and professionally managed tournament.',
    'is where football dreams become reality through hard work, teamwork, and determination.',
    'is a powerful football competition delivering thrilling encounters and unforgettable sporting drama.',
    'celebrates the true spirit of football through elite competition, passionate supporters, and incredible performances.',
  ];

  bool get isKnockout => selectedFormat?.toLowerCase() == 'knockout';

  @override
  void dispose() {
    _confettiController.dispose();
    for (var c in [
      nameController,
      locationController,
      startDateController,
      endDateController,
      playersController,
      substitutesController,
      _matchTimeCtrl,
      phoneNumberController,
      teamsController,
      ageLimitController,
      aboutController,
      entryFeeController,
      winnerPrizeController,
      runnerPrizeController,
      minAgeController,
      maxAgeController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String generateInviteCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return List.generate(6, (index) => chars[random.nextInt(chars.length)])
        .join();
  }

  void generateDescription() {
    final random = Random();
    final name = nameController.text.trim();
    final place = selectedDistrict ?? locationController.text.trim();
    final format = selectedFormat ?? 'football';
    final randomText = _descriptionTemplates[
        random.nextInt(_descriptionTemplates.length)];

    aboutController.text =
        '$name $randomText\n\n'
        'Tournament Format: $format\n'
        'Location: $place\n\n'
        'Prepare for an incredible football experience filled with passion, energy, and unforgettable moments.';
  }

  Future<void> pickDate(TextEditingController controller) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2200),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF00E5FF),
              surface: Color(0xFF101C2C),
              onSurface: Colors.white,
            ),
            dialogBackgroundColor: const Color(0xFF101C2C),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      controller.text = DateFormat('dd-MM-yyyy').format(picked);
    }
  }

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: const Color(0xFF00E5FF)),
      filled: true,
      fillColor: const Color(0xFF0F1A2A),
      labelStyle: GoogleFonts.montserrat(color: Colors.white70),
      floatingLabelStyle: GoogleFonts.montserrat(
        color: const Color(0xFF00E5FF),
        fontWeight: FontWeight.w700,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Color(0xFF00E5FF), width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
    );
  }

  Future<void> saveTournament() async {
    if (!_formKey.currentState!.validate()) return;

    final teamCount = int.tryParse(teamsController.text) ?? 0;
    if (isKnockout && !knockoutOptions.contains(teamCount)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ Knockout format requires 2, 4, 8...256 teams')),
      );
      return;
    }

    setState(() => isSaving = true);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final avatarList = ['assets/ava1.jpg'];
    final imageUrl = avatarList[Random().nextInt(avatarList.length)];

    try {
      await FirebaseFirestore.instance.collection('tournaments').add({
        'name': nameController.text.trim(),
        'location': locationController.text.trim(),
        'state': selectedState ?? '',
        'district': selectedDistrict ?? '',
        'startDate': startDateController.text.trim(),
        'endDate': endDateController.text.trim(),
        'playersOnGround': int.tryParse(playersController.text),
        'substitutes': int.tryParse(substitutesController.text),
        'matchTime': _matchTimeCtrl.text.trim(),
        'tournamentFormat': selectedFormat ?? 'Unknown',
        'teamsRequired': teamCount,
        'ageLimit': int.tryParse(ageLimitController.text),
        'minAge': int.tryParse(minAgeController.text),
        'maxAge': int.tryParse(maxAgeController.text),
        'phone': phoneNumberController.text.trim(),
        'about': aboutController.text.trim(),
        'entryFee': entryFeeController.text.trim(),
        'winnerPrize': winnerPrizeController.text.trim(),
        'runnerPrize': runnerPrizeController.text.trim(),
        'isPrivate': isPrivateTournament,
        'inviteCode': inviteCode,
        'imageUrl': imageUrl,
        'creatorId': uid ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'tournamentMetrics': matchMetrics,
      });

      if (!mounted) return;
      _confettiController.play();

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(20),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF101C2C),
                    Color(0xFF16253A),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.emoji_events,
                    color: Colors.amber,
                    size: 78,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Tournament Created!',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.bebasNeue(
                      fontSize: 38,
                      color: Colors.white,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your football competition is now live.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.montserrat(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFD54F),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'Awesome',
                        style: GoogleFonts.montserrat(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Tournament saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save tournament: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required Widget child,
    required IconData icon,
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
                      const Color(0xFF00E5FF).withOpacity(0.35),
                      const Color(0xFF00E5FF).withOpacity(0.10),
                    ],
                  ),
                  border: Border.all(
                    color: const Color(0xFF00E5FF).withOpacity(0.18),
                  ),
                ),
                child: Icon(icon, color: const Color(0xFF00E5FF), size: 20),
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

  Widget _textFieldSection({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
      style: GoogleFonts.montserrat(color: Colors.white),
      decoration: _inputStyle(label, icon),
    );
  }

  Widget _pillLabel(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF00E5FF).withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.18)),
      ),
      child: Text(
        text,
        style: GoogleFonts.montserrat(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final titleSize = (screenWidth * 0.11).clamp(30.0, 46.0);
    final inviteCodeReady = inviteCode.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF07111F),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF07111F),
        foregroundColor: Colors.white,
        centerTitle: false,
        title: Text(
          'Create Tournament',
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
              Color(0xFF07111F),
              Color(0xFF091625),
              Color(0xFF07111F),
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
                      color: const Color(0xFF00E5FF).withOpacity(0.14),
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
                      color: const Color(0xFFFFD54F).withOpacity(0.08),
                      blurRadius: 80,
                      spreadRadius: 18,
                    ),
                  ],
                ),
              ),
            ),
            ConfettiWidget(
              confettiController: _confettiController,
              shouldLoop: false,
              blastDirectionality: BlastDirectionality.explosive,
              gravity: 0.18,
              numberOfParticles: 24,
              emissionFrequency: 0.06,
              colors: const [
                Color(0xFFFFD54F),
                Color(0xFF00E5FF),
                Color(0xFF00E676),
                Colors.white,
              ],
            ),
            SafeArea(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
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
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _pillLabel('FOOTBALL TOURNAMENT PORTAL'),
                            const SizedBox(height: 16),
                            Text(
                              'BUILD YOUR LEGACY',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.bebasNeue(
                                fontSize: titleSize,
                                height: 0.95,
                                color: Colors.white,
                                letterSpacing: 2.0,
                                shadows: [
                                  Shadow(
                                    color: const Color(0xFF00E5FF).withOpacity(0.30),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                            ).animate().fadeIn(duration: 500.ms).slideY(
                                  begin: 0.14,
                                  end: 0,
                                  duration: 500.ms,
                                  curve: Curves.easeOutCubic,
                                ),
                            const SizedBox(height: 10),
                            Text(
                              'Create a tournament, define the rules, select the format, and launch it into the football universe.',
                              style: GoogleFonts.montserrat(
                                fontSize: 13.5,
                                height: 1.5,
                                color: Colors.white70,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      _sectionCard(
                        title: 'Tournament Basics',
                        subtitle: 'Enter the main details of your event.',
                        icon: Icons.emoji_events_outlined,
                        child: Column(
                          children: [
                            _textFieldSection(
                              controller: nameController,
                              label: 'Tournament Name',
                              icon: Icons.emoji_events,
                              validator: (v) =>
                                  v == null || v.isEmpty ? 'Required' : null,
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: locationController,
                              label: 'Location (e.g. Stadium)',
                              icon: Icons.location_on,
                              validator: (v) =>
                                  v == null || v.isEmpty ? 'Required' : null,
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: phoneNumberController,
                              label: 'Phone Number',
                              icon: Icons.phone,
                              keyboardType: TextInputType.phone,
                            ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'State & District',
                        subtitle: 'Choose where the tournament is hosted.',
                        icon: Icons.map_outlined,
                        child: Column(
                          children: [
                            DropdownButtonFormField<String>(
                              value: selectedState,
                              dropdownColor: const Color(0xFF101C2C),
                              decoration: _inputStyle('Select State', Icons.flag),
                              items: stateDistricts.keys
                                  .map(
                                    (state) => DropdownMenuItem(
                                      value: state,
                                      child: Text(
                                        state,
                                        style: GoogleFonts.montserrat(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) => setState(() {
                                selectedState = val;
                                selectedDistrict = null;
                              }),
                              validator: (v) => v == null ? 'Required' : null,
                              style: GoogleFonts.montserrat(color: Colors.white),
                            ),
                            if (selectedState != null) ...[
                              const SizedBox(height: 14),
                              DropdownButtonFormField<String>(
                                value: selectedDistrict,
                                dropdownColor: const Color(0xFF101C2C),
                                decoration:
                                    _inputStyle('Select District', Icons.map),
                                items: stateDistricts[selectedState]!
                                    .map(
                                      (d) => DropdownMenuItem(
                                        value: d,
                                        child: Text(
                                          d,
                                          style: GoogleFonts.montserrat(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) => setState(() => selectedDistrict = val),
                                validator: (v) => v == null ? 'Required' : null,
                                style: GoogleFonts.montserrat(color: Colors.white),
                              ),
                            ],
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Tournament Dates',
                        subtitle: 'Pick the start and end date.',
                        icon: Icons.calendar_month_outlined,
                        child: Column(
                          children: [
                            GestureDetector(
                              onTap: () => pickDate(startDateController),
                              child: AbsorbPointer(
                                child: _textFieldSection(
                                  controller: startDateController,
                                  label: 'Start Date',
                                  icon: Icons.calendar_today,
                                  validator: (v) =>
                                      v == null || v.isEmpty ? 'Required' : null,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            GestureDetector(
                              onTap: () => pickDate(endDateController),
                              child: AbsorbPointer(
                                child: _textFieldSection(
                                  controller: endDateController,
                                  label: 'End Date',
                                  icon: Icons.calendar_month,
                                  validator: (v) =>
                                      v == null || v.isEmpty ? 'Required' : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Match Setup',
                        subtitle: 'Set the on-field players, substitutes, and duration.',
                        icon: Icons.sports_soccer,
                        child: Column(
                          children: [
                            _textFieldSection(
                              controller: playersController,
                              label: 'Players on Ground',
                              icon: Icons.group,
                              keyboardType: TextInputType.number,
                              validator: (v) =>
                                  v == null || v.isEmpty ? 'Required' : null,
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: substitutesController,
                              label: 'Number of Substitutes',
                              icon: Icons.swap_horiz,
                              keyboardType: TextInputType.number,
                              validator: (v) =>
                                  v == null || v.isEmpty ? 'Required' : null,
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: _matchTimeCtrl,
                              label: 'Match Time (minutes)',
                              icon: Icons.access_time,
                              keyboardType: TextInputType.number,
                              validator: (val) {
                                if (val == null || val.isEmpty) {
                                  return 'Please enter match time';
                                }
                                final n = int.tryParse(val);
                                if (n == null || n <= 0) {
                                  return 'Enter a valid positive number';
                                }
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Format & Teams',
                        subtitle: 'Choose how your tournament will run.',
                        icon: Icons.sports_handball,
                        child: Column(
                          children: [
                            DropdownButtonFormField<String>(
                              value: selectedFormat,
                              dropdownColor: const Color(0xFF101C2C),
                              decoration:
                                  _inputStyle('Tournament Format', Icons.sports),
                              items: const [
                                DropdownMenuItem(
                                  value: 'Knockout',
                                  child: Text('Knockout'),
                                ),
                                DropdownMenuItem(
                                  value: 'League',
                                  child: Text('League'),
                                ),
                                DropdownMenuItem(
                                  value: 'GroupStage',
                                  child: Text('Group Stage + Knockout'),
                                ),
                              ],
                              onChanged: (val) => setState(() {
                                selectedFormat = val;
                                teamsController.clear();
                              }),
                              validator: (v) => v == null ? 'Required' : null,
                              style: GoogleFonts.montserrat(color: Colors.white),
                            ),
                            const SizedBox(height: 14),
                            isKnockout
                                ? DropdownButtonFormField<int>(
                                    value: int.tryParse(teamsController.text),
                                    dropdownColor: const Color(0xFF101C2C),
                                    decoration: _inputStyle(
                                      'Number of Teams Required',
                                      Icons.format_list_numbered,
                                    ),
                                    items: knockoutOptions
                                        .map(
                                          (val) => DropdownMenuItem(
                                            value: val,
                                            child: Text(
                                              '$val',
                                              style: GoogleFonts.montserrat(
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) =>
                                        teamsController.text = val?.toString() ?? '',
                                    validator: (v) => v == null ? 'Required' : null,
                                    style:
                                        GoogleFonts.montserrat(color: Colors.white),
                                  )
                                : _textFieldSection(
                                    controller: teamsController,
                                    label: 'Number of Teams Required',
                                    icon: Icons.format_list_numbered,
                                    keyboardType: TextInputType.number,
                                    validator: (v) =>
                                        v == null || v.isEmpty ? 'Required' : null,
                                  ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Age Rules',
                        subtitle: 'Set minimum and maximum age limits.',
                        icon: Icons.cake_outlined,
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _textFieldSection(
                                    controller: minAgeController,
                                    label: 'Min Age',
                                    icon: Icons.remove_circle_outline,
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _textFieldSection(
                                    controller: maxAgeController,
                                    label: 'Max Age',
                                    icon: Icons.add_circle_outline,
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: ageLimitController,
                              label: 'Age Limit (optional)',
                              icon: Icons.cake,
                              keyboardType: TextInputType.number,
                            ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Prize & Entry',
                        subtitle: 'Add entry fee and prize pool details.',
                        icon: Icons.workspace_premium_outlined,
                        child: Column(
                          children: [
                            _textFieldSection(
                              controller: entryFeeController,
                              label: 'Entry Fee',
                              icon: Icons.payments_outlined,
                              keyboardType: TextInputType.number,
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: winnerPrizeController,
                              label: 'Winner Prize',
                              icon: Icons.emoji_events_outlined,
                              keyboardType: TextInputType.number,
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: runnerPrizeController,
                              label: 'Runner-Up Prize',
                              icon: Icons.workspace_premium,
                              keyboardType: TextInputType.number,
                            ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Privacy Settings',
                        subtitle: 'Choose whether the tournament is public or private.',
                        icon: Icons.lock_outline,
                        child: Column(
                          children: [
                            SwitchListTile(
                              value: isPrivateTournament,
                              activeColor: const Color(0xFF00E5FF),
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                'Private Tournament',
                                style: GoogleFonts.montserrat(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                isPrivateTournament
                                    ? 'Only users with the invite code can join'
                                    : 'Visible to everyone',
                                style: GoogleFonts.montserrat(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              onChanged: (value) {
                                setState(() {
                                  isPrivateTournament = value;
                                  inviteCode = value ? generateInviteCode() : '';
                                });
                              },
                            ),
                            if (isPrivateTournament) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  color: Colors.white.withOpacity(0.05),
                                  border: Border.all(
                                    color: const Color(0xFF00E5FF).withOpacity(0.18),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Private Invite Code',
                                      style: GoogleFonts.montserrat(
                                        color: Colors.white70,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: SelectableText(
                                            inviteCodeReady ? inviteCode : '------',
                                            style: GoogleFonts.bebasNeue(
                                              fontSize: 34,
                                              letterSpacing: 4,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          onPressed: () {
                                            setState(() {
                                              inviteCode = generateInviteCode();
                                            });
                                          },
                                          icon: const Icon(Icons.shuffle),
                                          label: const Text('Regenerate'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'About Tournament',
                        subtitle: 'Write manually or generate an AI description.',
                        icon: Icons.description_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: generateDescription,
                                icon: const Icon(Icons.auto_awesome),
                                label: const Text('Generate AI Description'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFD54F),
                                  foregroundColor: Colors.black,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            _textFieldSection(
                              controller: aboutController,
                              label: 'About Tournament',
                              icon: Icons.description,
                              maxLines: 5,
                            ),
                          ],
                        ),
                      ),

                      _sectionCard(
                        title: 'Match Metrics to Track',
                        subtitle: 'Choose the stats you want in the tournament.',
                        icon: Icons.analytics_outlined,
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: matchMetrics.keys.map((metric) {
                            final active = matchMetrics[metric] ?? false;
                            return FilterChip(
                              label: Text(
                                metric,
                                style: GoogleFonts.montserrat(
                                  fontWeight: FontWeight.w700,
                                  color: active ? Colors.black : Colors.white,
                                ),
                              ),
                              selected: active,
                              onSelected: (val) {
                                setState(() => matchMetrics[metric] = val);
                              },
                              selectedColor: const Color(0xFFFFD54F),
                              backgroundColor: const Color(0xFF0F1A2A),
                              checkmarkColor: Colors.black,
                              side: BorderSide(
                                color: active
                                    ? const Color(0xFFFFD54F)
                                    : Colors.white.withOpacity(0.10),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            );
                          }).toList(),
                        ),
                      ),

                      const SizedBox(height: 8),

                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton.icon(
                          icon: isSaving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.black,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline),
                          label: Text(
                            isSaving ? 'Saving...' : 'Save Tournament',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.montserrat(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          onPressed: isSaving ? null : saveTournament,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFFD54F),
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            elevation: 0,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
