// File: goal_picker_dialog.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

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
  int? _creditedPlayerIndex;

  final Map<String, List<String>> _playersByTeam = {};
  final Map<String, String> _teamNames = {};
  bool _loading = true;
  String? _error;

  bool _ownGoal = false;
  bool _isPenalty = false;

  @override
  void initState() {
    super.initState();
    _loadAllTeamsAndPlayers();
  }

  Future<void> _loadAllTeamsAndPlayers() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournId)
          .collection('joinedTeams')
          .get();

      for (final doc in snap.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final teamId = doc.id;
        final teamName = (data['teamName'] as String?) ?? teamId;
        _teamNames[teamId] = teamName;

        final rawPlayers = data['players'] as List<dynamic>? ?? [];
        final names = <String>[];
        for (final p in rawPlayers) {
          if (p is Map<String, dynamic>) {
            names.add((p['name'] ?? 'Unknown').toString());
          } else {
            names.add(p.toString());
          }
        }
        _playersByTeam[teamId] = names;
      }

      setState(() {
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'Failed to load teams/players: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scorerTeamId = widget.teamId;
    final scorerTeamName = _teamNames[scorerTeamId] ?? scorerTeamId;
    final scorerPlayers = _playersByTeam[scorerTeamId] ?? [];

    final opponentTeamIds = _playersByTeam.keys.where((t) => t != scorerTeamId).toList();
    final opponentPlayers = <String>[];
    final opponentIndexToTeam = <int, String>{};
    int oppIdx = 0;
    for (final t in opponentTeamIds) {
      final list = _playersByTeam[t] ?? [];
      for (final name in list) {
        opponentPlayers.add(name);
        opponentIndexToTeam[oppIdx] = t;
        oppIdx++;
      }
    }

    return AlertDialog(
      title: Text(_loading ? 'Loading players...' : 'Add goal for ${scorerTeamName}'),
      content: SizedBox(
        width: double.maxFinite,
        child: _loading
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : (_error != null
                ? Center(child: Text(_error!))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Checkbox(value: _isPenalty, onChanged: (v) => setState(() => _isPenalty = v ?? false)),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('Penalty goal')),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(value: _ownGoal, onChanged: (v) => setState(() {
                            _ownGoal = v ?? false;
                            _scorerIndex = null;
                            _assistIndex = null;
                            _creditedPlayerIndex = null;
                          })),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('Own goal credited to opponent')),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Credited to: ${_ownGoal ? "Opponent team" : scorerTeamName}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 8),

                      if (!_ownGoal)
                        Expanded(
                          child: scorerPlayers.isEmpty
                              ? const Text('No players found for this team')
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Select scorer', style: TextStyle(fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 6),
                                    Expanded(
                                      child: ListView.builder(
                                        shrinkWrap: true,
                                        itemCount: scorerPlayers.length,
                                        itemBuilder: (c, i) {
                                          final name = scorerPlayers[i];
                                          final selected = _scorerIndex == i;
                                          return ListTile(
                                            title: Text(name),
                                            trailing: selected ? const Icon(Icons.check) : null,
                                            onTap: () => setState(() => _scorerIndex = i),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                        ),

                      if (!_ownGoal)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            const Text('Select assist (optional)', style: TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 120,
                              child: scorerPlayers.isEmpty
                                  ? const Text('No players available for assist')
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: scorerPlayers.length + 1,
                                      itemBuilder: (c, i) {
                                        if (i == 0) {
                                          return RadioListTile<int?>(
                                            value: -1,
                                            groupValue: _assistIndex ?? -1,
                                            onChanged: (_) => setState(() => _assistIndex = null),
                                            title: const Text('No assist'),
                                          );
                                        }
                                        final idx = i - 1;
                                        final name = scorerPlayers[idx];
                                        return RadioListTile<int>(
                                          value: idx,
                                          groupValue: _assistIndex,
                                          onChanged: (v) => setState(() => _assistIndex = v),
                                          title: Text(name),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),

                      if (_ownGoal)
                        Expanded(
                          child: opponentPlayers.isEmpty
                              ? const Text('No opponent players found')
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 8),
                                    const Text('Select opponent player to show as OG (optional)', style: TextStyle(fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 6),
                                    Expanded(
                                      child: ListView.builder(
                                        shrinkWrap: true,
                                        itemCount: opponentPlayers.length,
                                        itemBuilder: (c, i) {
                                          final name = opponentPlayers[i];
                                          final selected = _creditedPlayerIndex == i;
                                          return ListTile(
                                            title: Text(name),
                                            subtitle: Text(_teamNames[opponentIndexToTeam[i]] ?? ''),
                                            trailing: selected ? const Icon(Icons.check) : null,
                                            onTap: () => setState(() => _creditedPlayerIndex = i),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                    ],
                  )),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(null), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () {
            final bool ownGoal = _ownGoal;
            final opponentTeamIds = _playersByTeam.keys.where((t) => t != widget.teamId).toList();

            String creditedTeamId;
            String? creditedPlayerName;
            int? creditedPlayerIndex;

            if (ownGoal) {
              if (_creditedPlayerIndex != null) {
                int running = 0;
                String? foundTeam;
                String? foundName;
                for (final t in opponentTeamIds) {
                  final list = _playersByTeam[t] ?? [];
                  for (final name in list) {
                    if (running == _creditedPlayerIndex) {
                      foundTeam = t;
                      foundName = name;
                      break;
                    }
                    running++;
                  }
                  if (foundTeam != null) break;
                }
                creditedTeamId = foundTeam ?? (opponentTeamIds.isNotEmpty ? opponentTeamIds.first : widget.teamId);
                creditedPlayerName = foundName;
                creditedPlayerIndex = _creditedPlayerIndex;
              } else {
                creditedTeamId = opponentTeamIds.isNotEmpty ? opponentTeamIds.first : widget.teamId;
                creditedPlayerName = null;
                creditedPlayerIndex = null;
              }
            } else {
              creditedTeamId = widget.teamId;
              creditedPlayerName = null;
              creditedPlayerIndex = null;
            }

            final res = <String, dynamic>{
              'ownGoal': ownGoal,
              'isPenalty': _isPenalty,
              'scorerTeam': widget.teamId,
              'creditedTeamId': creditedTeamId,
              'scorerIndex': ownGoal ? null : _scorerIndex,
              'scorerName': ownGoal ? null : (_scorerIndex != null ? (_playersByTeam[widget.teamId] ?? [])[_scorerIndex!] : null),
              'assistIndex': _assistIndex,
              'assistName': _assistIndex == null ? null : (_playersByTeam[widget.teamId] ?? [])[_assistIndex!],
              'creditedPlayerIndex': creditedPlayerIndex,
              'creditedPlayerName': creditedPlayerName,
            };

            Navigator.of(context).pop(res);
          },
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}