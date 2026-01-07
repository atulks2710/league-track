import 'package:cloud_firestore/cloud_firestore.dart';

class PointsService {
  final FirebaseFirestore _db;

  PointsService([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  /// Ensure a points doc exists for a teamId. Uses teamId as the document id.
  Future<void> ensureTeamDoc(String tournId, String teamId, String teamName) async {
    final ref = _db.collection('tournaments').doc(tournId).collection('pointsTable').doc(teamId);
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'teamName': teamName,
        'matchesPlayed': 0,
        'wins': 0,
        'draws': 0,
        'losses': 0,
        'goalsFor': 0,
        'goalsAgainst': 0,
        'points': 0,
      });
    }
  }

  /// Atomically apply deltas for a single team using FieldValue.increment
  Future<void> applyDeltas({
    required String tournId,
    required String teamId,
    required int matchesPlayedDelta,
    required int winsDelta,
    required int drawsDelta,
    required int lossesDelta,
    required int goalsForDelta,
    required int goalsAgainstDelta,
    required int pointsDelta,
    String? teamNameForMerge,
  }) async {
    final ref = _db.collection('tournaments').doc(tournId).collection('pointsTable').doc(teamId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        // create initial doc if missing
        tx.set(ref, {
          'teamName': teamNameForMerge ?? teamId,
          'matchesPlayed': matchesPlayedDelta,
          'wins': winsDelta,
          'draws': drawsDelta,
          'losses': lossesDelta,
          'goalsFor': goalsForDelta,
          'goalsAgainst': goalsAgainstDelta,
          'points': pointsDelta,
        });
        return;
      }

      tx.update(ref, {
        'matchesPlayed': FieldValue.increment(matchesPlayedDelta),
        'wins': FieldValue.increment(winsDelta),
        'draws': FieldValue.increment(drawsDelta),
        'losses': FieldValue.increment(lossesDelta),
        'goalsFor': FieldValue.increment(goalsForDelta),
        'goalsAgainst': FieldValue.increment(goalsAgainstDelta),
        'points': FieldValue.increment(pointsDelta),
      });
    });
  }

  /// High-level helper to apply match result for both home and away.
  /// Use the joined-team doc ids for homeTeamId/awayTeamId.
  Future<void> applyMatchResult({
    required String tournId,
    required String homeTeamId,
    required String awayTeamId,
    required int homeGoals,
    required int awayGoals,
    String? homeTeamName,
    String? awayTeamName,
  }) async {
    final homeDeltaMp = 1;
    final awayDeltaMp = 1;

    int homePts = 0, awayPts = 0;
    int homeW = 0, awayW = 0, homeD = 0, awayD = 0, homeL = 0, awayL = 0;

    if (homeGoals > awayGoals) {
      homePts = 3; homeW = 1; awayL = 1;
    } else if (homeGoals < awayGoals) {
      awayPts = 3; awayW = 1; homeL = 1;
    } else {
      homePts = 1; awayPts = 1; homeD = 1; awayD = 1;
    }

    // always ensure docs exist with teamName if available
    await Future.wait([
      ensureTeamDoc(tournId, homeTeamId, homeTeamName ?? homeTeamId),
      ensureTeamDoc(tournId, awayTeamId, awayTeamName ?? awayTeamId),
    ]);

    // apply both updates concurrently but safely (each in its own transaction)
    await Future.wait([
      applyDeltas(
        tournId: tournId,
        teamId: homeTeamId,
        matchesPlayedDelta: homeDeltaMp,
        winsDelta: homeW,
        drawsDelta: homeD,
        lossesDelta: homeL,
        goalsForDelta: homeGoals,
        goalsAgainstDelta: awayGoals,
        pointsDelta: homePts,
        teamNameForMerge: homeTeamName,
      ),
      applyDeltas(
        tournId: tournId,
        teamId: awayTeamId,
        matchesPlayedDelta: awayDeltaMp,
        winsDelta: awayW,
        drawsDelta: awayD,
        lossesDelta: awayL,
        goalsForDelta: awayGoals,
        goalsAgainstDelta: homeGoals,
        pointsDelta: awayPts,
        teamNameForMerge: awayTeamName,
      ),
    ]);
  }

  /// Optional one-time migration to merge duplicate documents that share the same teamName.
  /// Keep one doc per teamName and aggregate numeric values under it.
  Future<void> mergeDuplicatesByTeamName(String tournId) async {
    final tableRef = _db.collection('tournaments').doc(tournId).collection('pointsTable');
    final all = await tableRef.get();
    final Map<String, List<QueryDocumentSnapshot>> byName = {};
    for (final doc in all.docs) {
      final data = doc.data() as Map<String, dynamic>;
      final name = (data['teamName'] as String?) ?? doc.id;
      byName.putIfAbsent(name, () => []).add(doc);
    }

    final batch = _db.batch();
    for (final entry in byName.entries) {
      final docs = entry.value;
      if (docs.length <= 1) continue;
      final keeper = docs.first;
      int matchesPlayed = 0, wins = 0, draws = 0, losses = 0, gf = 0, ga = 0, pts = 0;
      for (final d in docs) {
        final m = d.data() as Map<String, dynamic>;
        matchesPlayed += (m['matchesPlayed'] ?? 0) as int;
        wins += (m['wins'] ?? 0) as int;
        draws += (m['draws'] ?? 0) as int;
        losses += (m['losses'] ?? 0) as int;
        gf += (m['goalsFor'] ?? 0) as int;
        ga += (m['goalsAgainst'] ?? 0) as int;
        pts += (m['points'] ?? 0) as int;
      }
      batch.set(tableRef.doc(keeper.id), {
        'teamName': entry.key,
        'matchesPlayed': matchesPlayed,
        'wins': wins,
        'draws': draws,
        'losses': losses,
        'goalsFor': gf,
        'goalsAgainst': ga,
        'points': pts,
      }, SetOptions(merge: true));
      for (final d in docs.skip(1)) batch.delete(tableRef.doc(d.id));
    }
    await batch.commit();
  }
}