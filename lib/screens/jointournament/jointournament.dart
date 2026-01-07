import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class JoinTournamentScreen extends StatefulWidget {
  final Map<String, dynamic> tournamentData;
  final String docId;

  const JoinTournamentScreen({
    Key? key,
    required this.tournamentData,
    required this.docId,
  }) : super(key: key);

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

  @override
  void initState() {
    super.initState();

    // 1⃣ derive the same teamsRequired you used in the detail screen
    teamsRequired = widget.tournamentData['teamsRequired'] as int? ?? 0;

    // total players = onField + subs  
    final onField = widget.tournamentData['playersOnGround'] ?? 0;
    final subs = widget.tournamentData['substitutes'] ?? 0;
    totalPlayers = onField + subs;

    playerNameControllers =
        List.generate(totalPlayers, (_) => TextEditingController());
    dobControllers =
        List.generate(totalPlayers, (_) => TextEditingController());

    _checkTeamLimit();
  }

  /// Checks live team count once at start
  Future<void> _checkTeamLimit() async {
    final snap = await FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.docId)
        .collection('joinedTeams')
        .get();

    setState(() {
      isFull = snap.docs.length >= teamsRequired;
    });
  }

  @override
  void dispose() {
    teamNameController.dispose();
    for (final c in playerNameControllers) c.dispose();
    for (final d in dobControllers) d.dispose();
    super.dispose();
  }

  Future<void> pickLogo() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return;

    final file = File(image.path);
    final bytes = await image.readAsBytes();

    setState(() {
      teamLogoFile = file;
      teamLogoBytes = bytes;
    });
  }

  Future<void> _joinTournament() async {
    final name = teamNameController.text.trim();
    final playersComplete = playerNameControllers
        .every((c) => c.text.trim().isNotEmpty) &&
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
      // build player list
      final players = List.generate(totalPlayers, (i) {
        return {
          'name': playerNameControllers[i].text.trim(),
          'dob': dobControllers[i].text.trim(),
        };
      });

      // base team data
      final teamData = <String, dynamic>{
        'teamName': name,
        'players': players,
        'joinedAt': FieldValue.serverTimestamp(),
        'joinedBy': FirebaseAuth.instance.currentUser?.uid,
      };

      // optional logo upload
      if (teamLogoFile != null) {
        final ref = FirebaseStorage.instance
            .ref('teamLogos/${widget.docId}_$name');
        final uploadTask = ref.putFile(teamLogoFile!);
        final snap = await uploadTask;
        final url = await snap.ref.getDownloadURL();
        teamData['logo'] = url;
        debugPrint('✅ logo uploaded: $url');
      }

      // 2⃣ wrap add() in try/catch and log any firestore error
      debugPrint('➡️ Adding to joinedTeams: $teamData');
      await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .collection('joinedTeams')
          .add(teamData);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Joined successfully!')),
      );

      // 3⃣ return true so detail screen knows to refresh
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('❌ Join failed: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to join: $e')),
      );
    } finally {
      setState(() => isJoining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.tournamentData['name'] ?? 'Tournament';

    return Scaffold(
      appBar: AppBar(title: Text('Join $title')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: teamNameController,
              decoration: const InputDecoration(
                labelText: 'Team Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.image),
              label: const Text('Select Team Logo (optional)'),
              onPressed: pickLogo,
            ),
            if (teamLogoBytes != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Image.memory(teamLogoBytes!, height: 100),
              )
            else if (teamLogoFile != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Image.file(teamLogoFile!, height: 100),
              ),
            const SizedBox(height: 24),
            Text('Players ($totalPlayers)',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: totalPlayers,
              itemBuilder: (ctx, i) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: playerNameControllers[i],
                    decoration: InputDecoration(
                      labelText: 'Player ${i + 1} Name',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: DateTime(2005),
                        firstDate: DateTime(1950),
                        lastDate: DateTime.now(),
                      );
                      if (date != null) {
                        dobControllers[i].text =
                            '${date.day}-${date.month}-${date.year}';
                      }
                    },
                    child: AbsorbPointer(
                      child: TextField(
                        controller: dobControllers[i],
                        decoration: const InputDecoration(
                          labelText: 'Player DOB',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.cake),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              icon: isJoining
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check),
              label: Text(
                isFull
                    ? 'Team Limit Reached'
                    : isJoining
                        ? 'Joining…'
                        : 'Join Tournament',
              ),
              onPressed: (isJoining || isFull) ? null : _joinTournament,
              style: ElevatedButton.styleFrom(
                backgroundColor: isFull ? Colors.grey : Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}