import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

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

  String? selectedState;
  String? selectedDistrict;
  String? selectedFormat;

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

  bool get isKnockout => selectedFormat?.toLowerCase() == 'knockout';

  @override
  void dispose() {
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
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pickDate(TextEditingController controller) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2200),
    );
    if (picked != null) {
      controller.text = DateFormat('dd-MM-yyyy').format(picked);
    }
  }

  InputDecoration _inputStyle(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.grey[100],
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
    );
  }

  Future<void> saveTournament() async {
    if (!_formKey.currentState!.validate()) return;

    final teamCount = int.tryParse(teamsController.text) ?? 0;
    if (isKnockout && !knockoutOptions.contains(teamCount)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('⚠️ Knockout format requires 2, 4, 8...256 teams')),
      );
      return;
    }

    setState(() => isSaving = true);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final avatarList = ['assets/ava1.jpg'];
    final imageUrl = avatarList[Random().nextInt(avatarList.length)];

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
      'phone': phoneNumberController.text.trim(),
      'about': aboutController.text.trim(),
      'imageUrl': imageUrl,
      'creatorId': uid ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'tournamentMetrics': matchMetrics,
    });

    setState(() => isSaving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✅ Tournament saved')));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Create Tournament'),
        backgroundColor: Colors.deepPurple.shade700,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.deepPurple.shade700, Colors.purple.shade100],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: _inputStyle('Tournament Name', Icons.emoji_events),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                ),
                SizedBox(height: 16),
                TextFormField(
                  controller: locationController,
                  decoration: _inputStyle('Location (e.g. Stadium)', Icons.location_on),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                ),
                SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedState,
                  decoration: _inputStyle('Select State', Icons.flag),
                  items: stateDistricts.keys
                      .map((state) => DropdownMenuItem(value: state, child: Text(state)))
                      .toList(),
                  onChanged: (val) => setState(() {
                    selectedState = val;
                    selectedDistrict = null;
                  }),
                  validator: (v) => v == null ? 'Required' : null,
                ),
                SizedBox(height: 16),
                if (selectedState != null)
                  DropdownButtonFormField<String>(
                    value: selectedDistrict,
                    decoration: _inputStyle('Select District', Icons.map),
                    items: stateDistricts[selectedState]!
                        .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                        .toList(),
                    onChanged: (val) => setState(() => selectedDistrict = val),
                    validator: (v) => v == null ? 'Required' : null,
                  ),
                SizedBox(height: 16),GestureDetector(
  onTap: () => pickDate(startDateController),
  child: AbsorbPointer(
    child: TextFormField(
      controller: startDateController,
      decoration: _inputStyle('Start Date', Icons.calendar_today),
      validator: (v) => v == null || v.isEmpty ? 'Required' : null,
    ),
  ),
),
SizedBox(height: 16),

GestureDetector(
  onTap: () => pickDate(endDateController),
  child: AbsorbPointer(
    child: TextFormField(
      controller: endDateController,
      decoration: _inputStyle('End Date', Icons.calendar_month),
      validator: (v) => v == null || v.isEmpty ? 'Required' : null,
    ),
  ),
),
SizedBox(height: 16),TextFormField(
  controller: playersController,
  decoration: _inputStyle('Players on Ground', Icons.group),
  keyboardType: TextInputType.number,
  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
),
SizedBox(height: 16),

TextFormField(
  controller: substitutesController,
  decoration: _inputStyle('Number of Substitutes', Icons.swap_horiz),
  keyboardType: TextInputType.number,
  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
),
SizedBox(height: 16), 
                DropdownButtonFormField<String>(
                  value: selectedFormat,
                  decoration: _inputStyle('Tournament Format', Icons.sports),
                  items: [
                    DropdownMenuItem(value: 'Knockout', child: Text('Knockout')),
                    DropdownMenuItem(value: 'League', child: Text('League')),
                    DropdownMenuItem(value: 'GroupStage', child: Text('Group Stage + Knockout')),
                  ],
                  onChanged: (val) => setState(() {
                    selectedFormat = val;
                    teamsController.clear();
                  }),
                  validator: (v) => v == null ? 'Required' : null,
                ),
                SizedBox(height: 16),

                isKnockout
                    ? DropdownButtonFormField<int>(
                        decoration: _inputStyle('Number of Teams Required', Icons.format_list_numbered),
                        value: int.tryParse(teamsController.text),
                        items: knockoutOptions
                            .map((val) => DropdownMenuItem(value: val, child: Text('$val')))
                            .toList(),
                        onChanged: (val) => teamsController.text = val?.toString() ?? '',
                        validator: (v) => v == null ? 'Required' : null,
                      )
                    : TextFormField(
                        controller: teamsController,
                        decoration: _inputStyle('Number of Teams Required', Icons.format_list_numbered),
                        keyboardType: TextInputType.number,
                        validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                      ),
                SizedBox(height: 16),
TextFormField(
    controller: _matchTimeCtrl,
    keyboardType: TextInputType.number,
    decoration: const InputDecoration(
      labelText: 'Match Time (minutes)',
      border: OutlineInputBorder(),
    ),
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
 SizedBox(height: 16),
                TextFormField(
                  controller: ageLimitController,
                  decoration: _inputStyle('Age Limit (e.g. under 18)', Icons.cake_outlined),
                  keyboardType: TextInputType.number,
                ),
                SizedBox(height: 16),

                TextFormField(
                  controller: phoneNumberController,
                  decoration: _inputStyle('Phone Number', Icons.phone),
                  keyboardType: TextInputType.phone,
                ),
                SizedBox(height: 16),

                TextFormField(
                  controller: aboutController,
                  decoration: _inputStyle('About Tournament', Icons.description),
                  maxLines: 3,
                ),
                SizedBox(height: 24),

                Text(
                  '📊 Match Metrics to Track',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),

                Column(
                  children: matchMetrics.keys.map((metric) {
                    return CheckboxListTile(
                      title: Text(metric),
                      value: matchMetrics[metric],
                      onChanged: (val) => setState(() => matchMetrics[metric] = val ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: Colors.deepPurple,
                    );
                  }).toList(),
                ),
                SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    icon: isSaving
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Icon(Icons.check_circle_outline),
                    label: Text(
                      isSaving ? 'Saving...' : 'Save Tournament',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    onPressed: isSaving ? null : saveTournament,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green[600],
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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