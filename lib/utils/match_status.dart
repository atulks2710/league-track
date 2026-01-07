// lib/utils/match_status.dart

import 'package:flutter/material.dart';

/// A shared helper to compute the “status” string for a match,
/// covering live time, half-time, full-time, extra time, and penalties.
class MatchStatus {
  /// Returns a status label based on the current halfState, elapsed time,
  /// text controllers for scores, host flag, and ended flag.
  static String forState({
    required String halfState,
    required Duration elapsed,
    required TextEditingController scoreA,
    required TextEditingController scoreB,
    required bool isHost,
    required bool ended,
    String Function(Duration)? fmt,
  }) {
    // Default mm:ss formatter, overridable by [fmt]
    final _fmt = fmt ??
        (Duration d) {
          final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
          final s = (d.inSeconds % 60).toString().padLeft(2, '0');
          return '$m:$s';
        };

    switch (halfState) {
      case 'firstRunning':
        return 'LIVE • ${_fmt(elapsed)}';
      case 'secondRunning':
        return 'LIVE • ${_fmt(elapsed)}';
      case 'extra1Running':
        return 'ET 1 LIVE • ${_fmt(elapsed)}';
      case 'extra2Running':
        return 'ET 2 LIVE • ${_fmt(elapsed)}';
      case 'firstDone':
        return 'Half Time';
      case 'secondDone':
        final a = int.tryParse(scoreA.text) ?? 0;
        final b = int.tryParse(scoreB.text) ?? 0;
        if (a == b && isHost && !ended) return 'Tied — Start ET';
        return 'Full Time';
      case 'extra1Done':
        return 'Break';
      case 'extra2Done':
        return 'Full Time';
      case 'penaltiesDone':
        return 'Penalties';
      default:
        return 'VS';
    }
  }

  /// Convenience overload that takes raw integer scores instead of controllers.
  static String forStateData({
    required String halfState,
    required Duration elapsed,
    required int scoreA,
    required int scoreB,
    required bool isHost,
    required bool ended,
    String Function(Duration)? fmt,
  }) {
    // Wrap ints in dummy controllers for reuse of forState(...)
    final aCtrl = TextEditingController(text: scoreA.toString());
    final bCtrl = TextEditingController(text: scoreB.toString());

    final status = forState(
      halfState: halfState,
      elapsed: elapsed,
      scoreA: aCtrl,
      scoreB: bCtrl,
      isHost: isHost,
      ended: ended,
      fmt: fmt,
    );

    // Clean up controllers immediately
    aCtrl.dispose();
    bCtrl.dispose();

    return status;
  }
}