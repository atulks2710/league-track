import 'package:cloud_firestore/cloud_firestore.dart';

class PlayerStatsService {
  final FirebaseFirestore _db;
  PlayerStatsService([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  /// Increment goals for the player at `playerIndex` inside joinedTeams/<teamId>.players.
  /// Uses a transaction: reads the players array, updates the element, writes back.
  Future<void> incrementPlayerGoals({
    required String tournId,
    required String teamId,
    required int playerIndex,
    int incrementBy = 1,
  }) async {
    final ref = _db.collection('tournaments').doc(tournId).collection('joinedTeams').doc(teamId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        // No joinedTeams doc yet; create with empty players so caller can handle it
        tx.set(ref, {'players': []}, SetOptions(merge: true));
        return;
      }

      final data = snap.data() as Map<String, dynamic>;
      final rawPlayers = (data['players'] as List<dynamic>?) ?? [];

      // Convert to mutable list of Map to modify safely
      final players = rawPlayers.map<Map<String, dynamic>>((p) {
        if (p is Map) return Map<String, dynamic>.from(p as Map);
        return <String, dynamic>{};
      }).toList();

      if (playerIndex < 0 || playerIndex >= players.length) {
        // index out of range; nothing to do
        return;
      }

      final p = players[playerIndex];
      final cur = (p['goals'] is num) ? (p['goals'] as num).toInt() : (p['goals'] ?? 0);
      p['goals'] = cur + incrementBy;
      players[playerIndex] = p;

      tx.update(ref, {'players': players});
    });
  }
}