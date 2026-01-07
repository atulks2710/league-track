import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class GroupPlayersScreen extends StatefulWidget {
  final String docId;
  const GroupPlayersScreen({Key? key, required this.docId}) : super(key: key);

  @override
  State<GroupPlayersScreen> createState() => _GroupPlayersScreenState();
}

class _GroupPlayersScreenState extends State<GroupPlayersScreen> {
  String searchQuery = '';
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Helper to build the players stream reference
  CollectionReference get playersRef => FirebaseFirestore.instance
      .collection('tournaments')
      .doc(widget.docId)
      .collection('players');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Players'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => searchQuery = val.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search team or player name...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => searchQuery = '');
                        },
                      )
                    : null,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),

          // Expanded stream area
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: playersRef.snapshots(),
              builder: (context, snapshot) {
                // Error state
                if (snapshot.hasError) {
                  debugPrint('Firestore error (players): ${snapshot.error}');
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Failed to load players.', textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          Text(
                            snapshot.error.toString(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () => setState(() {}),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // Loading state
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                // Data available
                final docs = snapshot.data?.docs ?? [];
                // Map to typed entries
                final players = docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return {
                    'playerName': (data['playerName'] ?? '').toString(),
                    'teamName': (data['teamName'] ?? '').toString(),
                    'goals': data['goals'] ?? 0,
                  };
                }).toList();

                // Filter client-side (case-insensitive)
                final filtered = players.where((player) {
                  if (searchQuery.isEmpty) return true;
                  final name = player['playerName'].toString().toLowerCase();
                  final team = player['teamName'].toString().toLowerCase();
                  return name.contains(searchQuery) || team.contains(searchQuery);
                }).toList();

                // Group by team
                final grouped = <String, List<Map<String, dynamic>>>{};
                for (var p in filtered) {
                  final team = p['teamName'].toString().isEmpty ? 'Unknown Team' : p['teamName'].toString();
                  grouped.putIfAbsent(team, () => []).add(Map<String, dynamic>.from(p));
                }

                if (grouped.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        searchQuery.isEmpty ? 'No players found.' : 'No matches for "$searchQuery".',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  );
                }

                // Scrollable grouped list with pull-to-refresh
                return RefreshIndicator(
                  onRefresh: () async {
                    // re-run the stream by rebuilding
                    setState(() {});
                    await Future.delayed(const Duration(milliseconds: 300));
                  },
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: grouped.entries.map((entry) {
                      final teamName = entry.key;
                      final teamPlayers = entry.value;
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 3,
                        margin: const EdgeInsets.only(bottom: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                teamName,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ...teamPlayers.map((p) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          p['playerName'].toString(),
                                          style: const TextStyle(fontSize: 16),
                                        ),
                                      ),
                                      Text(
                                        '⚽ ${p['goals'].toString()}',
                                        style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}