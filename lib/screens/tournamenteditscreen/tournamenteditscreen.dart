import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class TournamentEditScreen extends StatefulWidget {
  final Map<String, dynamic> existingData;
  final String docId;

  const TournamentEditScreen({
    super.key,
    required this.existingData,
    required this.docId,
  });

  @override
  State<TournamentEditScreen> createState() => _TournamentEditScreenState();
}

class _TournamentEditScreenState extends State<TournamentEditScreen> {
  final _formKey = GlobalKey<FormState>();
  bool isUpdating = false;

  late TextEditingController nameController;
  late TextEditingController locationController;
  late TextEditingController startDateController;
  late TextEditingController endDateController;
  late TextEditingController playersController;
  late TextEditingController substitutesController;
  late TextEditingController matchTimeController;
  late TextEditingController phoneNumberController;
  late TextEditingController teamsController;
  late TextEditingController ageLimitController;
  late TextEditingController aboutController;

  String? selectedState;
  String? selectedDistrict;
  String? selectedFormat;

  final Map<String, List<String>> stateDistricts = {
    'Kerala': ['Ernakulam', 'Thrissur', 'Kottayam', 'Kozhikode'],
    'Tamil Nadu': ['Chennai', 'Madurai', 'Coimbatore'],
    'Karnataka': ['Bangalore', 'Mysore', 'Mangalore'],
  };

  final knockoutOptions = [2, 4, 8, 16, 32, 64, 128, 256];
  late Map<String, bool> matchMetrics;

  bool get isKnockout => selectedFormat?.toLowerCase() == 'knockout';

  @override
  void initState() {
    super.initState();
    final d = widget.existingData;

    nameController = TextEditingController(text: d['name']);
    locationController = TextEditingController(text: d['location']);
    startDateController = TextEditingController(text: d['startDate']);
    endDateController = TextEditingController(text: d['endDate']);
    playersController = TextEditingController(text: '${d['playersOnGround'] ?? ''}');
    substitutesController = TextEditingController(text: '${d['substitutes'] ?? ''}');
    matchTimeController = TextEditingController(text: d['matchTime']);
    phoneNumberController = TextEditingController(text: d['phone'] ?? '');
    teamsController = TextEditingController(text: '${d['teamsRequired'] ?? ''}');
    ageLimitController = TextEditingController(text: '${d['ageLimit'] ?? ''}');
    aboutController = TextEditingController(text: d['about'] ?? '');

    selectedState = d['state'];
    selectedDistrict = d['district'];
    selectedFormat = d['tournamentFormat'];
    matchMetrics = Map<String, bool>.from(d['tournamentMetrics'] ?? {});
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

  Future<void> updateTournament() async {
    if (!_formKey.currentState!.validate()) return;
    final teamCount = int.tryParse(teamsController.text) ?? 0;

    if (isKnockout && !knockoutOptions.contains(teamCount)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('⚠️ Knockout format requires 2, 4, 8...256 teams')),
      );
      return;
    }

    try {
      setState(() => isUpdating = true);
      await FirebaseFirestore.instance.collection('tournaments').doc(widget.docId).update({
        'name': nameController.text.trim(),
        'location': locationController.text.trim(),
        'state': selectedState ?? '',
        'district': selectedDistrict ?? '',
        'startDate': startDateController.text.trim(),
        'endDate': endDateController.text.trim(),
        'playersOnGround': int.tryParse(playersController.text),
        'substitutes': int.tryParse(substitutesController.text),
        'matchTime': matchTimeController.text.trim(),
        'tournamentFormat': selectedFormat ?? 'Unknown',
        'teamsRequired': teamCount,
        'ageLimit': int.tryParse(ageLimitController.text),
        'phone': phoneNumberController.text.trim(),
        'about': aboutController.text.trim(),
        'tournamentMetrics': matchMetrics,
      });
      setState(() => isUpdating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✅ Tournament updated')));
      Navigator.pop(context,true);
    } catch (e) {
      setState(() => isUpdating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('🚫 Update failed: $e')));
    }
  }  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Edit Tournament')),
      body: SingleChildScrollView(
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
                decoration: _inputStyle('Location', Icons.location_on),
                validator: (v) => v == null || v.isEmpty ? 'Required' : null,
              ),
              SizedBox(height: 16),

              DropdownButtonFormField<String>(
                value: selectedState,
                decoration: _inputStyle('Select State', Icons.flag),
                items: stateDistricts.keys
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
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
              SizedBox(height: 16),

              GestureDetector(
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
              SizedBox(height: 16),

              TextFormField(
                controller: playersController,
                decoration: _inputStyle('Players on Ground', Icons.group),
                keyboardType: TextInputType.number,
                validator: (v) => v == null || v.isEmpty ? 'Required' : null,
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: substitutesController,
                decoration: _inputStyle('Substitutes', Icons.swap_horiz),
                keyboardType: TextInputType.number,
                validator: (v) => v == null || v.isEmpty ? 'Required' : null,
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: matchTimeController,
                decoration: _inputStyle('Match Time (in minutes)', Icons.access_time),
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
                onChanged: (val) {
                  setState(() {
                    selectedFormat = val;
                    teamsController.clear();
                  });
                },
                validator: (v) => v == null ? 'Required' : null,
              ),
              SizedBox(height: 16),

              isKnockout
                  ? DropdownButtonFormField<int>(
                      decoration: _inputStyle('Teams Required', Icons.format_list_numbered),
                      value: int.tryParse(teamsController.text),
                      items: knockoutOptions
                          .map((val) => DropdownMenuItem(value: val, child: Text('$val')))
                          .toList(),
                      onChanged: (val) => teamsController.text = val?.toString() ?? '',
                      validator: (v) => v == null ? 'Required' : null,
                    )
                  : TextFormField(
                      controller: teamsController,
                      decoration: _inputStyle('Teams Required', Icons.format_list_numbered),
                      keyboardType: TextInputType.number,
                      validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                    ),
              SizedBox(height: 16),

              TextFormField(
                controller: ageLimitController,
                decoration: _inputStyle('Age Limit', Icons.cake),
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

              Text('📊 Match Metrics to Track', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
                  icon: isUpdating
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Icon(Icons.save),
                  label: Text(
                    isUpdating ? 'Updating...' : 'Update Tournament',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  onPressed: isUpdating ? null : updateTournament,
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
    );
  }
}