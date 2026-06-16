// File: lib/services/player_stats_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
class PlayerStatsService {
  final FirebaseFirestore _db;
  PlayerStatsService([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  /// Increment goals for the player at `playerIndex` inside joinedTeams/<teamId>.players.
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
        // Create minimal doc so future calls have a place to write
        tx.set(ref, {'players': []}, SetOptions(merge: true));
        return;
      }

      final data = snap.data() as Map<String, dynamic>? ?? {};
      final rawPlayers = (data['players'] as List<dynamic>?) ?? [];

      // Normalize to List<Map<String, dynamic>>
      final players = <Map<String, dynamic>>[];
      for (final p in rawPlayers) {
        if (p is Map<String, dynamic>) players.add(Map<String, dynamic>.from(p));
        else if (p is Map) players.add(Map<String, dynamic>.from(p.cast()));
        else players.add(<String, dynamic>{});
      }

      if (playerIndex < 0 || playerIndex >= players.length) {
        // index out of range; nothing to do
        return;
      }

      final p = players[playerIndex];
      final dynamic curRaw = p['goals'];
      int cur = 0;
      if (curRaw is int) cur = curRaw;
      else if (curRaw is num) cur = curRaw.toInt();
      else if (curRaw is String) cur = int.tryParse(curRaw) ?? (double.tryParse(curRaw)?.toInt() ?? 0);

      p['goals'] = cur + incrementBy;
      players[playerIndex] = p;

      tx.update(ref, {'players': players});
    });
  }

  /// Increment assists for the player at `playerIndex`.
  Future<void> incrementPlayerAssists({
    required String tournId,
    required String teamId,
    required int playerIndex,
    int incrementBy = 1,
  }) async {
    final ref = _db.collection('tournaments').doc(tournId).collection('joinedTeams').doc(teamId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);

      if (!snap.exists) {
        tx.set(ref, {'players': []}, SetOptions(merge: true));
        return;
      }

      final data = snap.data() as Map<String, dynamic>? ?? {};
      final rawPlayers = (data['players'] as List<dynamic>?) ?? [];

      final players = <Map<String, dynamic>>[];
      for (final p in rawPlayers) {
        if (p is Map<String, dynamic>) players.add(Map<String, dynamic>.from(p));
        else if (p is Map) players.add(Map<String, dynamic>.from(p.cast()));
        else players.add(<String, dynamic>{});
      }

      if (playerIndex < 0 || playerIndex >= players.length) return;

      final p = players[playerIndex];
      final dynamic curRaw = p['assists'];
      int cur = 0;
      if (curRaw is int) cur = curRaw;
      else if (curRaw is num) cur = curRaw.toInt();
      else if (curRaw is String) cur = int.tryParse(curRaw) ?? (double.tryParse(curRaw)?.toInt() ?? 0);

      p['assists'] = cur + incrementBy;
      players[playerIndex] = p;

      tx.update(ref, {'players': players});
    });
  }
}