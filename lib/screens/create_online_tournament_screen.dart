import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class CreateOnlineTournamentScreen extends StatefulWidget {
  const CreateOnlineTournamentScreen({super.key});

  @override
  State<CreateOnlineTournamentScreen> createState() =>
      _CreateOnlineTournamentScreenState();
}

class _CreateOnlineTournamentScreenState
    extends State<CreateOnlineTournamentScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _privateCodeController = TextEditingController();

  final TextEditingController _prizePoolController = TextEditingController();
  final TextEditingController _entryFeeController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _rulesController = TextEditingController();
  final TextEditingController _contactLinkController = TextEditingController();

  String? _selectedType;
  int? _selectedTeamCount;
  String _visibility = 'Public';
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  Uint8List? _pickedImageBytes;
  String? _pickedImageName;

  bool _isLoading = false;

  late final AnimationController _footballController;

  @override
  void initState() {
    super.initState();
    _footballController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _privateCodeController.dispose();
    _prizePoolController.dispose();
    _entryFeeController.dispose();
    _descriptionController.dispose();
    _rulesController.dispose();
    _contactLinkController.dispose();
    _footballController.dispose();
    super.dispose();
  }

  List<int> _teamCountOptionsForType(String? type) {
    if (type == 'League') {
      return List<int>.generate(63, (index) => index + 2);
    } else if (type == 'Round Robin') {
      return List<int>.generate(61, (index) => index + 4);
    } else if (type == 'Knock Out') {
      return [2, 4, 8, 16, 32, 64];
    }
    return [];
  }

  bool _isPowerOfTwo(int value) {
    if (value < 2) return false;
    return (value & (value - 1)) == 0;
  }

  bool _isValidTeamCountForSelectedType() {
    if (_selectedType == null || _selectedTeamCount == null) {
      return false;
    }

    if (_selectedType == 'League') {
      return _selectedTeamCount! >= 2;
    }

    if (_selectedType == 'Round Robin') {
      return _selectedTeamCount! >= 4;
    }

    if (_selectedType == 'Knock Out') {
      return _isPowerOfTwo(_selectedTeamCount!);
    }

    return false;
  }

  String? _validationMessage() {
    if (_nameController.text.trim().isEmpty) {
      // Name is optional in your logic, but this keeps the form feeling complete.
      // If you want it strictly optional, remove this block.
    }

    if (_prizePoolController.text.trim().isEmpty) {
      return 'Please enter prize pool.';
    }

    if (_entryFeeController.text.trim().isEmpty) {
      return 'Please enter entry fee.';
    }

    if (_selectedType == null) {
      return 'Please select tournament type.';
    }
    if (_selectedTeamCount == null) {
      return 'Please select team count.';
    }
    if (!_isValidTeamCountForSelectedType()) {
      return 'Selected team count is not valid for $_selectedType.';
    }
    if (_selectedDate == null) {
      return 'Please select tournament date.';
    }
    if (_selectedTime == null) {
      return 'Please select tournament time.';
    }

    if (_visibility == 'Private') {
      final code = _privateCodeController.text.trim().toUpperCase();

      if (code.isEmpty) {
        return 'Please create a private password.';
      }
      if (code.length < 6) {
        return 'Private password must be minimum 6 characters.';
      }
    }

    return null;
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$day/$month/$year';
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  Future<void> _pickImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      if (file.bytes == null) return;

      setState(() {
        _pickedImageBytes = file.bytes;
        _pickedImageName = file.name;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image pick failed: $e')),
      );
    }
  }

  Future<String?> _uploadImageIfNeeded() async {
    if (_pickedImageBytes == null) return null;

    const cloudName = 'dvrzhdeas';
    const uploadPreset = 'football_app'; // change if your preset name is different

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );

    final request = http.MultipartRequest('POST', uri);
    request.fields['upload_preset'] = uploadPreset;
    request.fields['folder'] = 'online_tournaments';

    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        _pickedImageBytes!,
        filename: _pickedImageName ?? 'tournament_banner.jpg',
      ),
    );

    final response = await request.send();
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode == 200) {
      final data = jsonDecode(responseBody) as Map<String, dynamic>;
      return data['secure_url'] as String?;
    }

    throw Exception('Cloudinary upload failed: ${response.statusCode} $responseBody');
  }

  void _showSuccessDialog(String code) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0B1220),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Private Tournament Created 🎉',
            style: TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Share this password with your friends:',
                style: TextStyle(color: Colors.grey.shade300),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFC4B5FD).withOpacity(0.18),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        code,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: code));
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Code copied')),
                        );
                      },
                      icon: const Icon(
                        Icons.copy,
                        color: Color(0xFFE9D5FF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Only people with this password can join your private tournament.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade400,
                  height: 1.35,
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF67E8F9),
                foregroundColor: Colors.black,
              ),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveTournament() async {
    final validation = _validationMessage();
    if (validation != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(validation)),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });
    _footballController.repeat();

    try {
      final user = FirebaseAuth.instance.currentUser;
      final imageUrl = await _uploadImageIfNeeded();

      final privateCode = _visibility == 'Private'
          ? _privateCodeController.text.trim().toUpperCase()
          : null;

      final tournamentName = _nameController.text.trim().isEmpty
          ? '${_selectedType ?? 'Online Tournament'}'
          : _nameController.text.trim();

      final scheduledDateTime = DateTime(
        _selectedDate!.year,
        _selectedDate!.month,
        _selectedDate!.day,
        _selectedTime!.hour,
        _selectedTime!.minute,
      );

      await FirebaseFirestore.instance.collection('online_tournaments').add({
        'name': tournamentName,
        'description': _descriptionController.text.trim(),
        'type': _selectedType,
        'teamCount': _selectedTeamCount,
        'prizePool': _prizePoolController.text.trim(),
        'entryFee': _entryFeeController.text.trim(),
        'rules': _rulesController.text.trim(),
        'groupLink': _contactLinkController.text.trim(),
        'startDate': _formatDate(_selectedDate!),
        'startTime': _formatTime(_selectedTime!),
        'startDateTime': Timestamp.fromDate(scheduledDateTime),
        'imageUrl': imageUrl ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'status': 'upcoming',
        'visibility': _visibility,
        'privateCode': privateCode,
        'creatorId': user?.uid ?? '',
        'creatorName': user?.displayName ?? user?.email ?? 'Creator',
      });

      if (!mounted) return;

      if (_visibility == 'Private' && privateCode != null) {
        _showSuccessDialog(privateCode);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tournament created successfully')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to create tournament: $e')),
      );
    } finally {
      _footballController.stop();
      _footballController.reset();

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildDatePicker() {
    return Expanded(
      child: InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: DateTime.now(),
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 3650)),
          );
          if (picked != null) {
            setState(() {
              _selectedDate = picked;
            });
          }
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Date',
            filled: true,
            fillColor: const Color(0xFF111827),
            labelStyle: TextStyle(color: Colors.grey.shade300),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF67E8F9)),
            ),
          ),
          child: Text(
            _selectedDate == null ? 'Select date' : _formatDate(_selectedDate!),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _buildTimePicker() {
    return Expanded(
      child: InkWell(
        onTap: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.now(),
          );
          if (picked != null) {
            setState(() {
              _selectedTime = picked;
            });
          }
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Time',
            filled: true,
            fillColor: const Color(0xFF111827),
            labelStyle: TextStyle(color: Colors.grey.shade300),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF67E8F9)),
            ),
          ),
          child: Text(
            _selectedTime == null ? 'Select time' : _formatTime(_selectedTime!),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: Colors.grey.shade300),
      filled: true,
      fillColor: const Color(0xFF111827),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF67E8F9)),
      ),
      prefixIcon: icon == null
          ? null
          : Icon(
              icon,
              color: const Color(0xFFC4B5FD),
            ),
    );
  }

  Widget _sectionBox({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0F172A),
            const Color(0xFF111827),
            const Color(0xFF312E81).withOpacity(0.28),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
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

  Widget _privatePasswordField() {
    return TextField(
      controller: _privateCodeController,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: [
        LengthLimitingTextInputFormatter(6),
        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
        _UpperCaseTextFormatter(),
      ],
      style: const TextStyle(color: Colors.white),
      decoration: _fieldDecoration(
        'Create Private Password',
        icon: Icons.lock_outline_rounded,
      ).copyWith(
        hintText: 'EXAMPLE: ATUL66',
        hintStyle: TextStyle(color: Colors.grey.shade500),
      ),
    );
  }

  Widget _numberField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? prefixText,
    String? hintText,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      style: const TextStyle(color: Colors.white),
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: _fieldDecoration(label, icon: icon).copyWith(
        prefixText: prefixText,
        prefixStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        hintText: hintText,
        hintStyle: TextStyle(color: Colors.grey.shade500),
      ),
    );
  }

  Widget _multiLineField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 4,
    String? hintText,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: _fieldDecoration(label, icon: icon).copyWith(
        hintText: hintText,
        hintStyle: TextStyle(color: Colors.grey.shade500),
      ),
    );
  }

  Widget _infoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF38BDF8),
            Color(0xFF8B5CF6),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CREATE ESPORTS TOURNAMENT',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Host professional online competitions with prizes, entry fees and private lobbies.',
            style: TextStyle(
              fontSize: 14,
              color: Colors.black87,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewCard() {
    final prize = _prizePoolController.text.trim().isEmpty
        ? '0'
        : _prizePoolController.text.trim();
    final fee = _entryFeeController.text.trim().isEmpty
        ? '0'
        : _entryFeeController.text.trim();
    final title = _nameController.text.trim().isEmpty
        ? (_selectedType ?? 'Tournament')
        : _nameController.text.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: const Color(0xFF0B1220),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Preview',
            style: TextStyle(
              color: Colors.grey.shade300,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pill('Prize ₹$prize', const Color(0xFF67E8F9)),
              _pill('Entry ₹$fee', const Color(0xFFC4B5FD)),
              _pill(_visibility, _visibility == 'Private'
                  ? const Color(0xFFF87171)
                  : const Color(0xFF34D399)),
              if (_selectedType != null) _pill(_selectedType!, Colors.white),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) {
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
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final teamOptions = _teamCountOptionsForType(_selectedType);

    return Scaffold(
      backgroundColor: const Color(0xFF030712),
      appBar: AppBar(
        title: const Text('Create Online Tournament'),
        backgroundColor: const Color(0xFF0B1220),
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF020617),
              Color(0xFF0F172A),
              Color(0xFF111827),
              Color(0xFF1E1B4B),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _infoCard(),
                const SizedBox(height: 18),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.97, end: 1.0),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  builder: (context, value, child) {
                    return Transform.scale(scale: value, child: child);
                  },
                  child: _sectionBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tournament Setup',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Choose the format, price, visibility, schedule and branding.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade300,
                          ),
                        ),
                        const SizedBox(height: 18),
                        _previewCard(),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _nameController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _fieldDecoration(
                            'Tournament Name (optional)',
                            icon: Icons.sports_soccer_rounded,
                          ).copyWith(
                            hintText: 'Weekend Cup, Elite League, etc.',
                            hintStyle: TextStyle(color: Colors.grey.shade500),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _multiLineField(
                          controller: _descriptionController,
                          label: 'Tournament Description (optional)',
                          icon: Icons.description_outlined,
                          maxLines: 4,
                          hintText:
                              'Write a short intro for players to understand the event quickly.',
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _numberField(
                                controller: _prizePoolController,
                                label: 'Prize Pool',
                                icon: Icons.emoji_events_outlined,
                                prefixText: '₹ ',
                                hintText: '5000',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _numberField(
                                controller: _entryFeeController,
                                label: 'Entry Fee',
                                icon: Icons.payments_outlined,
                                prefixText: '₹ ',
                                hintText: '50',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          value: _selectedType,
                          dropdownColor: const Color(0xFF0F172A),
                          style: const TextStyle(color: Colors.white),
                          decoration: _fieldDecoration(
                            'Tournament Type',
                            icon: Icons.category_outlined,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'League',
                              child: Text('League'),
                            ),
                            DropdownMenuItem(
                              value: 'Round Robin',
                              child: Text('Round Robin'),
                            ),
                            DropdownMenuItem(
                              value: 'Knock Out',
                              child: Text('Knock Out'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              _selectedType = value;
                              final options =
                                  _teamCountOptionsForType(_selectedType);
                              if (_selectedTeamCount == null ||
                                  !options.contains(_selectedTeamCount)) {
                                _selectedTeamCount = null;
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<int>(
                          value: _selectedTeamCount,
                          dropdownColor: const Color(0xFF0F172A),
                          style: const TextStyle(color: Colors.white),
                          decoration: _fieldDecoration(
                            'Team Count',
                            icon: Icons.groups_rounded,
                          ),
                          items: teamOptions
                              .map(
                                (team) => DropdownMenuItem<int>(
                                  value: team,
                                  child: Text('$team Teams'),
                                ),
                              )
                              .toList(),
                          onChanged: _selectedType == null
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedTeamCount = value;
                                  });
                                },
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          value: _visibility,
                          dropdownColor: const Color(0xFF0F172A),
                          style: const TextStyle(color: Colors.white),
                          decoration: _fieldDecoration(
                            'Tournament Visibility',
                            icon: Icons.visibility_outlined,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'Public',
                              child: Text('Public'),
                            ),
                            DropdownMenuItem(
                              value: 'Private',
                              child: Text('Private'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              _visibility = value ?? 'Public';
                            });
                          },
                        ),
                        if (_visibility == 'Private') ...[
                          const SizedBox(height: 16),
                          _privatePasswordField(),
                          const SizedBox(height: 8),
                          Text(
                            'Use uppercase letters and numbers only. Maximum 6 characters.',
                            style: TextStyle(
                              color: Colors.grey.shade400,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _buildDatePicker(),
                            const SizedBox(width: 12),
                            _buildTimePicker(),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _multiLineField(
                          controller: _rulesController,
                          label: 'Tournament Rules',
                          icon: Icons.rule_folder_outlined,
                          maxLines: 4,
                          hintText:
                              'No cheating\nBe on time\nRespect all players\nAdmin decisions are final',
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _contactLinkController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _fieldDecoration(
                            'WhatsApp / Discord Link (Optional)',
                            icon: Icons.link_rounded,
                          ).copyWith(
                            hintText: 'https://chat.whatsapp.com/...',
                            hintStyle: TextStyle(color: Colors.grey.shade500),
                          ),
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: _pickImage,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF111827),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.08),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0B1220),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          const Color(0xFFC4B5FD).withOpacity(
                                        0.14,
                                      ),
                                    ),
                                  ),
                                  child: _pickedImageBytes == null
                                      ? const Icon(
                                          Icons.image_outlined,
                                          color: Color(0xFF67E8F9),
                                        )
                                      : ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: Image.memory(
                                            _pickedImageBytes!,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _pickedImageBytes == null
                                        ? 'Upload Tournament Banner (Optional)'
                                        : 'Photo selected: ${_pickedImageName ?? 'image'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.upload_file,
                                  color: Color(0xFFE9D5FF),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: _PressScaleButton(
                            onPressed: _isLoading ? null : _saveTournament,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF67E8F9),
                                    Color(0xFFC4B5FD),
                                  ],
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        const Color(0xFF67E8F9).withOpacity(0.20),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 250),
                                  child: _isLoading
                                      ? Row(
                                          key: const ValueKey('creating'),
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            RotationTransition(
                                              turns: _footballController,
                                              child: const Icon(
                                                Icons.sports_soccer_rounded,
                                                color: Colors.black,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            const Text(
                                              'CREATING...',
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.black,
                                              ),
                                            ),
                                          ],
                                        )
                                      : const Text(
                                          'CREATE TOURNAMENT',
                                          key: ValueKey('idle'),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black,
                                          ),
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
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF67E8F9).withOpacity(0.08),
                        const Color(0xFFC4B5FD).withOpacity(0.08),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Text(
                    'League: minimum 2 teams, host can add more.\n'
                    'Round Robin: minimum 4 teams.\n'
                    'Knock Out: only 2, 4, 8, 16, 32, 64 teams.\n'
                    'Private tournaments use your own password.\n'
                    'Prize pool, entry fee, rules, and group link are saved for your home page.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.grey.shade300,
                      fontWeight: FontWeight.w600,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],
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
      onTapDown: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapCancel: widget.onPressed == null
          ? null
          : () => setState(() => _pressed = false),
      onTapUp: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = false),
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