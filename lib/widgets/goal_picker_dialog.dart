import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Returns Map<String, dynamic>? with keys:
/// { 'scorerIndex': int, 'scorerName': String, 'assistIndex': int? , 'assistName': String? }
class GoalPickerDialog extends StatefulWidget {
  final String tournId;
  final String teamId;

  const GoalPickerDialog({
    Key? key,
    required this.tournId,
    required this.teamId,
  }) : super(key: key);

  @override
  _GoalPickerDialogState createState() => _GoalPickerDialogState();
}

class _GoalPickerDialogState extends State<GoalPickerDialog> {
  int? _scorerIndex;
  int? _assistIndex;

  List<Map<String, dynamic>> _players = [];
  bool _loading = true;
  String? _teamName;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPlayers();
  }
Future<void> _loadPlayers() async {
  try {
    final teamDoc = await FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournId)
        .collection('joinedTeams')
        .doc(widget.teamId)
        .get();

    final teamData = teamDoc.data() as Map<String, dynamic>? ?? {};
    _teamName = teamData['teamName'] as String? ?? widget.teamId;

    final rawPlayers = teamData['players'] as List<dynamic>? ?? [];

    _players = rawPlayers.map<Map<String, dynamic>>((p) {
      final m = p as Map<String, dynamic>;
      return {
        'name': m['name'] ?? 'Unknown',
        'goals': (m['goals'] is num) ? m['goals'] : 0,
      };
    }).toList();

    setState(() => _loading = false);
    print('Loaded ${_players.length} players for team $_teamName');
  } catch (e) {
    setState(() {
      _loading = false;
      _error = 'Failed to load players: $e';
    });
  }
}

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_teamName == null ? 'Pick players' : 'Goal for $_teamName'),
      content: SizedBox(
        width: double.maxFinite,
        child: _loading
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            : (_error != null
                ? Center(child: Text(_error!))
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Select scorer',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 8),

                        SizedBox(
                          height: 180,
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: _players.length,
                            itemBuilder: (ctx, i) {
                              final p = _players[i];
                              return RadioListTile<int>(
                                value: i,
                                groupValue: _scorerIndex,
                                onChanged: (v) =>
                                    setState(() => _scorerIndex = v),
                                title: Text('${p['name']}'),
                                subtitle: Text('${p['goals']} goals'),
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: 12),

                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Select assist (optional)',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 8),

                        SizedBox(
                          height: 140,
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: _players.length + 1,
                            itemBuilder: (ctx, i) {
                              if (i == 0) {
                                return RadioListTile<int?>(
                                  value: -1,
                                  groupValue: _assistIndex ?? -1,
                                  onChanged: (_) =>
                                      setState(() => _assistIndex = null),
                                  title: const Text('No assist'),
                                );
                              }
                              final idx = i - 1;
                              final p = _players[idx];
                              return RadioListTile<int>(
                                value: idx,
                                groupValue: _assistIndex,
                                onChanged: (v) =>
                                    setState(() => _assistIndex = v),
                                title: Text('${p['name']}'),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  )),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: (_scorerIndex == null)
              ? null
              : () {
                  final res = <String, dynamic>{
                    'scorerIndex': _scorerIndex!,
                    'scorerName': _players[_scorerIndex!]['name'],
                    'assistIndex': _assistIndex,
                    'assistName': _assistIndex == null
                        ? null
                        : _players[_assistIndex!]['name'],
                  };
                  Navigator.of(context).pop(res);
                },
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
