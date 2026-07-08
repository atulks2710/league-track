import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class JoinOnlineTournamentPage extends StatefulWidget {
  final String tournamentId;

  const JoinOnlineTournamentPage({
    super.key,
    required this.tournamentId,
  });

  @override
  State<JoinOnlineTournamentPage> createState() =>
      _JoinOnlineTournamentPageState();
}

class _JoinOnlineTournamentPageState extends State<JoinOnlineTournamentPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController nameController = TextEditingController();
  final TextEditingController teamController = TextEditingController();
  final TextEditingController ageController = TextEditingController();

  final ImagePicker _imagePicker = ImagePicker();

  Uint8List? _selectedImageBytes;
  String? _selectedImageName;

  Uint8List? _paymentScreenshotBytes;
  String? _paymentScreenshotName;

  bool _isJoining = false;

  late final AnimationController _joiningController;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _joiningController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    nameController.dispose();
    teamController.dispose();
    ageController.dispose();
    _joiningController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  int _safeInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _safeText(dynamic value, [String fallback = '-']) {
    final text = (value ?? '').toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String _tournamentTitle(Map<String, dynamic> data) {
    return (data['name'] ?? 'Online Tournament').toString();
  }

  String _typeText(Map<String, dynamic> data) {
    return (data['type'] ?? '-').toString();
  }

  String _formatVisibility(Map<String, dynamic> data) {
    return (data['visibility'] ?? 'Public').toString();
  }

  String _statusText(Map<String, dynamic> data) {
    final raw = (data['status'] ?? 'upcoming').toString().toLowerCase();
    if (raw == 'live' || raw == 'ongoing') return 'Live 🔴';
    if (raw == 'completed' || raw == 'finished') return 'Completed ✅';
    return 'Upcoming';
  }

  Color _statusBg(Map<String, dynamic> data) {
    final raw = (data['status'] ?? 'upcoming').toString().toLowerCase();
    if (raw == 'live' || raw == 'ongoing') {
      return const Color(0xFFEF4444).withOpacity(0.14);
    }
    if (raw == 'completed' || raw == 'finished') {
      return const Color(0xFF22C55E).withOpacity(0.14);
    }
    return const Color(0xFF38BDF8).withOpacity(0.14);
  }

  Color _statusFg(Map<String, dynamic> data) {
    final raw = (data['status'] ?? 'upcoming').toString().toLowerCase();
    if (raw == 'live' || raw == 'ongoing') {
      return const Color(0xFFFCA5A5);
    }
    if (raw == 'completed' || raw == 'finished') {
      return const Color(0xFF86EFAC);
    }
    return const Color(0xFF7DD3FC);
  }

  String _moneyText(dynamic value) {
    final text = (value ?? '').toString().trim();
    if (text.isEmpty || text == '0') return '₹0';
    if (text.startsWith('₹')) return text;
    return '₹$text';
  }

  Future<void> _pickTeamLogo() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );

    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    setState(() {
      _selectedImageBytes = bytes;
      _selectedImageName = picked.name;
    });
  }

  Future<void> _pickPaymentScreenshot() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );

    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    setState(() {
      _paymentScreenshotBytes = bytes;
      _paymentScreenshotName = picked.name;
    });
  }

  Future<String?> _uploadToCloudinary({
    required Uint8List bytes,
    required String fileName,
    required String folder,
  }) async {
    const cloudName = 'dvrzhdeas';
    const uploadPreset = 'football_app';

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = uploadPreset
      ..fields['folder'] = folder
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: fileName,
        ),
      );

    final response = await request.send();
    final responseText = await response.stream.bytesToString();

    if (response.statusCode == 200) {
      final decoded = jsonDecode(responseText) as Map<String, dynamic>;
      return decoded['secure_url']?.toString();
    }

    throw Exception(
      'Cloudinary upload failed (${response.statusCode}): $responseText',
    );
  }

  Future<String?> _uploadTeamLogoIfNeeded() async {
    if (_selectedImageBytes == null) return null;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    return _uploadToCloudinary(
      bytes: _selectedImageBytes!,
      fileName: '${DateTime.now().millisecondsSinceEpoch}_logo.jpg',
      folder: 'online_tournament_joins/${widget.tournamentId}/${user.uid}',
    );
  }

  Future<String?> _uploadPaymentScreenshotIfNeeded() async {
    if (_paymentScreenshotBytes == null) return null;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    return _uploadToCloudinary(
      bytes: _paymentScreenshotBytes!,
      fileName: '${DateTime.now().millisecondsSinceEpoch}_payment.jpg',
      folder: 'online_tournament_payments/${widget.tournamentId}/${user.uid}',
    );
  }

  Future<void> _showSuccessDialog() async {
    if (!mounted) return;

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return const _JoinSuccessDialog();
      },
    ).then((_) {
      if (mounted) {
        Navigator.pop(context);
      }
    });
  }

  Future<void> _joinTournament(Map<String, dynamic> data) async {
    if (!_formKey.currentState!.validate()) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first')),
      );
      return;
    }

    setState(() {
      _isJoining = true;
    });

    try {
      final tournamentRef = FirebaseFirestore.instance
          .collection('online_tournaments')
          .doc(widget.tournamentId);

      final participantsRef = tournamentRef.collection('participants');
      final participantDoc = participantsRef.doc(user.uid);

      final tournamentSnap = await tournamentRef.get();
      final tournamentData = tournamentSnap.data() ?? <String, dynamic>{};
      final maxTeams = _safeInt(tournamentData['teamCount']);
      final requiresPaymentScreenshot = _safeInt(tournamentData['entryFee']) > 0;

      final existingParticipantSnap = await participantDoc.get();
      final participantsSnap = await participantsRef.get();

      final alreadyJoined = existingParticipantSnap.exists;
      final currentParticipants = participantsSnap.docs.length;

      if (!alreadyJoined && maxTeams > 0 && currentParticipants >= maxTeams) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tournament FULL')),
        );
        return;
      }

      if (requiresPaymentScreenshot && _paymentScreenshotBytes == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Payment screenshot is required because the entry fee is above zero.',
            ),
          ),
        );
        return;
      }

      final teamLogoUrl = await _uploadTeamLogoIfNeeded();
      final paymentScreenshotUrl = await _uploadPaymentScreenshotIfNeeded();

      await participantDoc.set({
        'userId': user.uid,
        'name': nameController.text.trim(),
        'teamName': teamController.text.trim(),
        'age': int.tryParse(ageController.text.trim()) ?? 0,
        'teamLogoUrl': teamLogoUrl ?? '',
        'teamLogoName': _selectedImageName ?? '',
        'paymentScreenshotUrl': paymentScreenshotUrl ?? '',
        'paymentScreenshotName': _paymentScreenshotName ?? '',
        'paymentStatus': paymentScreenshotUrl == null
            ? (requiresPaymentScreenshot ? 'not_submitted' : 'not_required')
            : 'pending',
        'email': user.email ?? '',
        'photoUrl': user.photoURL ?? '',
        'joinedAt': FieldValue.serverTimestamp(),
        'role': 'participant',
        'tournamentId': widget.tournamentId,
        'tournamentName': _tournamentTitle(tournamentData),
      }, SetOptions(merge: true));

      if (!mounted) return;

      await _showSuccessDialog();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isJoining = false;
        });
      }
    }
  }

  Widget _inputField(
    String label,
    TextEditingController controller, {
    bool isNumber = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: isNumber ? TextInputType.number : TextInputType.text,
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Required';
          }
          if (isNumber && int.tryParse(value.trim()) == null) {
            return 'Enter a valid number';
          }
          return null;
        },
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Colors.grey.shade300),
          filled: true,
          fillColor: const Color(0xFF0B1220),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF67E8F9)),
          ),
        ),
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1220),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.08),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF67E8F9)),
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

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 22,
          decoration: BoxDecoration(
            color: const Color(0xFF22D3EE),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(width: 10),
        Icon(icon, color: const Color(0xFF67E8F9), size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color == const Color(0xFFC4B5FD)
              ? const Color(0xFFE9D5FF)
              : color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _heroHeader(Map<String, dynamic> data) {
    final imageUrl = (data['imageUrl'] ?? '').toString();
    final status = _statusText(data);
    final title = _tournamentTitle(data);
    final prize = _moneyText(data['prizePool']);
    final fee = _moneyText(data['entryFee']);

    return Container(
      width: double.infinity,
      height: 340,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF020617),
            Color(0xFF0F172A),
            Color(0xFF111827),
            Color(0xFF1E1B4B),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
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
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF22D3EE).withOpacity(0.18),
                        blurRadius: 60,
                        spreadRadius: 20,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.sports_soccer_rounded,
                    size: 58,
                    color: Color(0xFF67E8F9),
                  ),
                ),
              ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.black.withOpacity(0.08),
                  Colors.black.withOpacity(0.35),
                  Colors.black.withOpacity(0.86),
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
                _chip(status, const Color(0xFF67E8F9)),
                const Spacer(),
                if (imageUrl.isNotEmpty)
                  _chip('BANNER', const Color(0xFFC4B5FD)),
              ],
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 18,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.96, end: 1.0),
              duration: const Duration(milliseconds: 450),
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
                          title,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            shadows: [
                              Shadow(blurRadius: 8, color: Colors.black54),
                            ],
                          ),
                        ),
                      ),
                      const _LivePulseDot(),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(_safeText(data['type']), const Color(0xFF22D3EE)),
                      _chip(_safeText(data['visibility']), const Color(0xFFC4B5FD)),
                      _chip('Prize $prize', const Color(0xFFFBBF24)),
                      _chip('Entry $fee', const Color(0xFF34D399)),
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

  Widget _heroCountCard(Map<String, dynamic> data, int currentCount, int maxTeams) {
   final double progress =
    maxTeams <= 0
        ? 0.0
        : (currentCount / maxTeams).clamp(0.0, 1.0).toDouble();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0F172A),
            Color(0xFF111827),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_rounded, color: Color(0xFF67E8F9)),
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
                  color: Color(0xFFE9D5FF),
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
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF22D3EE),
              ),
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

  Widget _uploadBox({
    required String title,
    required String subtitle,
    required Uint8List? bytes,
    required String? fileName,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1220),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF22D3EE).withOpacity(0.16),
                ),
              ),
              child: bytes == null
                  ? const Icon(
                      Icons.image_outlined,
                      color: Color(0xFF67E8F9),
                      size: 30,
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.cover,
                        width: 62,
                        height: 62,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                bytes == null ? subtitle : '$title selected: ${fileName ?? 'image'}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(
              Icons.add_photo_alternate_outlined,
              color: Color(0xFF67E8F9),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentNoteBox({required bool isRequired}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Text(
        isRequired
            ? 'Payment screenshot is required because this tournament has an entry fee above zero.'
            : 'Payment screenshot is optional here. If you upload it, it will be saved with your participant record for later verification.',
        style: TextStyle(
          color: Colors.grey.shade300,
          height: 1.45,
        ),
      ),
    );
  }

  Widget _joiningOverlay() {
    if (!_isJoining) return const SizedBox.shrink();

    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.55),
        child: Center(
          child: Container(
            width: 220,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1220),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF67E8F9).withOpacity(0.12),
                  blurRadius: 24,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RotationTransition(
                  turns: _joiningController,
                  child: Container(
                    width: 74,
                    height: 74,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF67E8F9),
                          Color(0xFFC4B5FD),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF67E8F9).withOpacity(0.2),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.sports_soccer_rounded,
                      color: Colors.black,
                      size: 38,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Joining Tournament...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Please wait',
                  style: TextStyle(
                    color: Colors.grey.shade300,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({
  required Widget child,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [
          Color(0xFF0F172A),
          Color(0xFF111827),
          Color(0xFF0B1324),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: Colors.white.withOpacity(0.08),
      ),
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
  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFF07111F),
      appBar: AppBar(
        title: const Text('Join Tournament'),
        backgroundColor: const Color(0xFF0B1220),
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('online_tournaments')
            .doc(widget.tournamentId)
            .snapshots(),
        builder: (context, tournamentSnapshot) {
          if (tournamentSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF22D3EE),
              ),
            );
          }

          if (!tournamentSnapshot.hasData || !tournamentSnapshot.data!.exists) {
            return Center(
              child: Text(
                'Tournament not found',
                style: TextStyle(color: Colors.grey.shade300),
              ),
            );
          }

          final data = tournamentSnapshot.data!.data() ?? <String, dynamic>{};
          final needsPaymentScreenshot = _safeInt(data['entryFee']) > 0;

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('online_tournaments')
                .doc(widget.tournamentId)
                .collection('participants')
                .snapshots(),
            builder: (context, participantsSnapshot) {
              final participantDoc = currentUser == null
                  ? null
                  : FirebaseFirestore.instance
                      .collection('online_tournaments')
                      .doc(widget.tournamentId)
                      .collection('participants')
                      .doc(currentUser.uid);

              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: participantDoc?.snapshots(),
                builder: (context, userParticipantSnapshot) {
                  final visibility = _formatVisibility(data);
                  final maxTeams = _safeInt(data['teamCount']);
                  final currentCount = participantsSnapshot.data?.docs.length ?? 0;
                  final alreadyJoined = userParticipantSnapshot.data?.exists ?? false;
                  final isFull =
                      maxTeams > 0 && currentCount >= maxTeams && !alreadyJoined;
                  final joinButtonDisabled =
                      _isJoining || alreadyJoined || isFull;

                  return Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFF020617),
                          Color(0xFF0B1120),
                          Color(0xFF111827),
                          Color(0xFF1E1B4B),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Stack(
                      children: [
                        SingleChildScrollView(
                          key: const PageStorageKey<String>('join_online_tournament_scroll'),
                          controller: _scrollController,
                          child: Column(
                        children: [
                          _heroHeader(data),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                _heroCountCard(data, currentCount, maxTeams),
                                const SizedBox(height: 14),
                                _sectionCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _sectionTitle(
                                        'Join Form',
                                        Icons.login_rounded,
                                      ),
                                      const SizedBox(height: 16),
                                      Form(
                                        key: _formKey,
                                        child: Column(
                                          children: [
                                            _inputField('Your Name', nameController),
                                            _inputField('Team Name', teamController),
                                            _inputField(
                                              'Age',
                                              ageController,
                                              isNumber: true,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      _uploadBox(
                                        title: 'Team Logo',
                                        subtitle:
                                            'Choose Team Logo (Optional, temporary)',
                                        bytes: _selectedImageBytes,
                                        fileName: _selectedImageName,
                                        onTap: _pickTeamLogo,
                                      ),
                                      const SizedBox(height: 12),
                                      _uploadBox(
                                        title: 'Payment Screenshot',
                                        subtitle: needsPaymentScreenshot
                                            ? 'Upload Payment Screenshot (Required)'
                                            : 'Upload Payment Screenshot (Optional)',
                                        bytes: _paymentScreenshotBytes,
                                        fileName: _paymentScreenshotName,
                                        onTap: _pickPaymentScreenshot,
                                      ),
                                      const SizedBox(height: 10),
                                      _paymentNoteBox(
                                        isRequired: needsPaymentScreenshot,
                                      ),
                                      const SizedBox(height: 14),
                                      SizedBox(
                                        width: double.infinity,
                                        height: 54,
                                        child: ElevatedButton.icon(
                                          onPressed: joinButtonDisabled
                                              ? null
                                              : () => _joinTournament(data),
                                          icon: Icon(
                                            alreadyJoined
                                                ? Icons.check_circle
                                                : isFull
                                                    ? Icons.lock
                                                    : Icons.login_rounded,
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: alreadyJoined
                                                ? const Color(0xFF334155)
                                                : isFull
                                                    ? const Color(0xFFF87171)
                                                    : const Color(0xFF22D3EE),
                                            foregroundColor: alreadyJoined || isFull
                                                ? Colors.white
                                                : Colors.black,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                            ),
                                          ),
                                          label: _isJoining
                                              ? const SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2.5,
                                                    color: Colors.black,
                                                  ),
                                                )
                                              : Text(
                                                  alreadyJoined
                                                      ? 'ALREADY JOINED'
                                                      : isFull
                                                          ? 'FULL'
                                                          : 'JOIN TOURNAMENT',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _sectionCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _sectionTitle(
                                        'Tournament Summary',
                                        Icons.dashboard_rounded,
                                      ),
                                      const SizedBox(height: 14),
                                      _infoTile(
                                        icon: Icons.emoji_events_rounded,
                                        title: 'Prize Pool',
                                        value: _moneyText(data['prizePool']),
                                      ),
                                      _infoTile(
                                        icon: Icons.payments_rounded,
                                        title: 'Entry Fee',
                                        value: _moneyText(data['entryFee']),
                                      ),
                                      _infoTile(
                                        icon: Icons.visibility_outlined,
                                        title: 'Visibility',
                                        value: visibility,
                                      ),
                                      _infoTile(
                                        icon: Icons.category_outlined,
                                        title: 'Type',
                                        value: _typeText(data),
                                      ),
                                      _infoTile(
                                        icon: Icons.calendar_month_outlined,
                                        title: 'Date',
                                        value: _safeText(data['startDate']),
                                      ),
                                      _infoTile(
                                        icon: Icons.schedule_rounded,
                                        title: 'Time',
                                        value: _safeText(data['startTime']),
                                      ),
                                      _infoTile(
                                        icon: Icons.people_alt_outlined,
                                        title: 'Joined Slots',
                                        value:
                                            '$currentCount / ${maxTeams == 0 ? '-' : maxTeams}',
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF111827),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: Colors.white.withOpacity(0.08),
                                          ),
                                        ),
                                        child: Text(
                                          alreadyJoined
                                              ? 'You have already joined this tournament.'
                                              : isFull
                                                  ? 'Tournament is full right now. Joining is locked.'
                                                  : 'Fill the form above and submit your details. Screenshot upload is required when the entry fee is above zero, and optional otherwise.',
                                          style: TextStyle(
                                            color: Colors.grey.shade300,
                                            height: 1.45,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _sectionCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _sectionTitle(
                                        'Need-to-know Info',
                                        Icons.info_outline_rounded,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Prize pool, entry fee, capacity, and status are shown here to make the registration feel more premium and clear.',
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
                                          _chip('Slots', const Color(0xFF60A5FA)),
                                          _chip('Optional Uploads', const Color(0xFFC4B5FD)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                            ),
                          ),
                        ],
                      ),
                        ),
                        _joiningOverlay(),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _LivePulseDot extends StatelessWidget {
  const _LivePulseDot();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.75, end: 1.08),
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

class _JoinSuccessDialog extends StatefulWidget {
  const _JoinSuccessDialog();

  @override
  State<_JoinSuccessDialog> createState() => _JoinSuccessDialogState();
}

class _JoinSuccessDialogState extends State<_JoinSuccessDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _star(double size, double opacity) {
    return Icon(
      Icons.auto_awesome_rounded,
      size: size,
      color: Colors.white.withOpacity(opacity),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0B1220),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [
              Color(0xFF0B1220),
              Color(0xFF111827),
              Color(0xFF1E1B4B),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF22D3EE).withOpacity(0.12),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF22C55E).withOpacity(0.14),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF22C55E).withOpacity(0.18),
                        blurRadius: 30,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
                RotationTransition(
                  turns: _controller,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF67E8F9),
                          Color(0xFFC4B5FD),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF67E8F9).withOpacity(0.20),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.sports_soccer_rounded,
                      color: Colors.black,
                      size: 36,
                    ),
                  ),
                ),
                Positioned(top: 2, left: 8, child: _star(16, 0.95)),
                Positioned(top: 10, right: 6, child: _star(14, 0.8)),
                Positioned(bottom: 8, left: 10, child: _star(13, 0.7)),
                Positioned(bottom: 10, right: 8, child: _star(15, 0.85)),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Joined Successfully!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You are now part of this tournament.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade300,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.03),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withOpacity(0.06)),
              ),
              child: Text(
                'Your team has been registered. Get ready for kickoff!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.grey.shade200,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF22D3EE),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'OK',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}