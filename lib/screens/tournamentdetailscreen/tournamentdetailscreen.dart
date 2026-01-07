import 'package:appdemo/screens/groupstagestatsscreen/groupstagestatsscreen.dart';
import 'package:appdemo/screens/jointournament/jointournament.dart';
import 'package:appdemo/screens/knockoutstatsscreen/knockoutstatsscreen.dart';
import 'package:appdemo/screens/leaguestatscreen/leaguestatsscreen.dart';
import 'package:appdemo/screens/tournamenteditscreen/tournamenteditscreen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class TournamentDetailScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final String docId;

  const TournamentDetailScreen({
    Key? key,
    required this.data,
    required this.docId,
  }) : super(key: key);

  @override
  State<TournamentDetailScreen> createState() =>
      _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen> {
  late Map<String, dynamic> _tournamentData;
  bool _isCreator = false;
  bool _isLoading = true;
int _teamsJoined = 0;
bool _isFull = false;

  @override
  void initState() {
    super.initState();
    _tournamentData = widget.data;
    _setCreatorFlag();
    _loadTournamentData();
  }

  Future<void> _setCreatorFlag() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && _tournamentData['creatorId'] == user.uid) {
      setState(() => _isCreator = true);
    }
  }

  Future<void> _loadTournamentData() async {
    setState(() => _isLoading = true);
    try {
      final snap = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.docId)
          .get();
      _tournamentData = snap.data() ?? {};
      final joinedSnap = await FirebaseFirestore.instance
         .collection('tournaments')
         .doc(widget.docId)
         .collection('joinedTeams')
         .get();
     _teamsJoined = joinedSnap.docs.length;

     // 3. Check if full
     final required = (_tournamentData['teamsRequired'] as int?) ?? 0;
     _isFull = _teamsJoined >= required;

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading tournament: $e')),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshAll() async {
    await _loadTournamentData();
  }

  @override
  Widget build(BuildContext context) {
    final format = (_tournamentData['tournamentFormat'] ?? 'Unknown')
        .toString();
    final formatLower = format.toLowerCase();
    final teamsRequired =
        (_tournamentData['teamsRequired'] as int?) ?? 0;

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_tournamentData['name'] ?? 'Tournament'),
          backgroundColor: Colors.deepPurple.shade700,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_tournamentData['name'] ?? 'Tournament'),
        backgroundColor: Colors.deepPurple.shade700,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshAll,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 140),
              child: Column(
                children: [
                  _animatedDetail(
                    context,
                    Icons.location_on,
                    'Location',
                    _tournamentData['location'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.flag,
                    'State',
                    _tournamentData['state'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.map,
                    'District',
                    _tournamentData['district'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.calendar_today,
                    'Start Date',
                    _tournamentData['startDate'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.calendar_month,
                    'End Date',
                    _tournamentData['endDate'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.group,
                    'Players on Ground',
                    '${_tournamentData['playersOnGround'] ?? '-'}',
                  ),
                  _animatedDetail(
                    context,
                    Icons.swap_horiz,
                    'Substitutes',
                    '${_tournamentData['substitutes'] ?? '-'}',
                  ),
                  _animatedDetail(
                    context,
                    Icons.access_time,
                    'Match Duration',
                    '${_tournamentData['matchTime'] ?? '-'} min',
                  ),
                  _animatedDetail(
                    context,
                    Icons.format_list_numbered,
                    'Teams Required',
                    '$teamsRequired',
                  ),
                  _animatedDetail(
                    context,
                    Icons.cake,
                    'Age Limit',
                    '${_tournamentData['ageLimit'] ?? '-'}',
                  ),
                  _animatedDetail(
                    context,
                    Icons.phone,
                    'Contact',
                    _tournamentData['phone'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.info_outline,
                    'About',
                    _tournamentData['about'] ?? '',
                  ),
                  _animatedDetail(
                    context,
                    Icons.sports,
                    'Format',
                    format,
                  ),
 _animatedDetail(
                   context,
                   Icons.group,
                   'Teams Joined',
                   '$_teamsJoined / $teamsRequired',
                ),

                  // Metrics Chips
                  if (_tournamentData['tournamentMetrics'] is Map) ...[
                    const SizedBox(height: 24),
                    Text(
                      '📊 Metrics Tracked',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: (_tournamentData['tournamentMetrics']
                              as Map<String, dynamic>)
                          .entries
                          .where((e) => e.value == true)
                          .map((e) => Chip(
                                label: Text(e.key),
                                backgroundColor:
                                    Colors.deepPurple.shade100,
                                labelStyle: TextStyle(
                                    color: Colors.deepPurple.shade800),
                              ))
                          .toList(),
                    ),
                  ],

                  // Edit / Delete for creator
                  if (_isCreator) ...[
                    const SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ElevatedButton.icon(
                          icon: const Icon(Icons.edit),
                          label: const Text('Edit'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(12)),
                          ),
                          onPressed: () async {
                            final updated =
                                await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TournamentEditScreen(
                                  docId: widget.docId,
                                  existingData: _tournamentData,
                                ),
                              ),
                            );
                            if (updated == true) {
                              await _refreshAll();
                            }
                          },
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.delete),
                          label: const Text('Delete'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(12)),
                          ),
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text(
                                    'Delete Tournament'),
                                content: const Text(
                                    'Are you sure you want to delete this tournament?'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, true),
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              await FirebaseFirestore.instance
                                  .collection('tournaments')
                                  .doc(widget.docId)
                                  .delete();
                              Navigator.pop(context);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Bottom bar: Stats + real-time Join button
          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: Row(
              children: [
                // VIEW STATS
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.analytics_outlined),
                    label: const Text('View Stats'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.indigo.shade600,
                      foregroundColor: Colors.white,
                      padding:
                          const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 6,
                    ),
                    onPressed: () {
                      Widget target;
                      switch (formatLower) {
                        case 'knockout':
                          target = KnockoutStatsScreen(
                            tournamentData: _tournamentData,
                            docId: widget.docId,
                          );
                          break;
                        case 'league':
                        case 'roundrobin':
                          target = LeagueStatsScreen(
                            tournamentData: _tournamentData,
                            docId: widget.docId,
                          );
                          break;
                        case 'groupstage':
                          target = GroupStageStatsScreen(
                            tournamentData: _tournamentData,
                            docId: widget.docId,
                          );
                          break;
                        default:
                          target = Scaffold(
                            appBar: AppBar(
                                title:
                                    const Text('Unsupported Format')),
                            body: const Center(
                              child: Text(
                                  'This tournament format is not supported.'),
                            ),
                          );
                      }
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => target),
                      );
                    },
                  ),
                ),

                const SizedBox(width: 12),
 ElevatedButton.icon(
        icon: const Icon(Icons.how_to_reg),
        label: const Text('Join Tournament'),
        style: ElevatedButton.styleFrom(
       
        ),
        onPressed: _isFull
        ? null: () async {
           final didJoin = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => JoinTournamentScreen(
                          tournamentData: _tournamentData,
                          docId: widget.docId,
                        ),
                      ),
                    );

                    // if user just joined, refresh details
                    if (didJoin == true) {
                      _refreshAll();
                    }
                  },
      )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _animatedDetail(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    Color? color,
  }) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      builder: (context, opacity, _) => Opacity(
        opacity: opacity,
        child: Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: ListTile(
            leading: Icon(icon, color: color ?? Colors.deepPurple),
            title: Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(value,
                style: TextStyle(
                    color: Colors.grey[700], fontSize: 15)),
          ),
        ),
      ),
    );
  }
}