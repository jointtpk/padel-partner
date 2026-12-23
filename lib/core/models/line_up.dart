import 'dart:math';

import 'game.dart';

/// Who stands on each place of the court: one entry per place, null when it is
/// open. Everyone in the game gets a place. Those without a usable one in
/// [positions] (player id → place) take the first open places, in the order
/// they joined, so the line-up is right before the host arranges anything.
List<String?> lineUpOf(Game game, [Map<String, int>? positions]) {
  final placed = positions ?? game.positions;
  final slots = List<String?>.filled(
      max(game.total, game.playerIds.length).clamp(1, 4), null);
  final waiting = <String>[];
  for (final id in game.playerIds) {
    final slot = placed[id];
    if (slot != null && slot >= 0 && slot < slots.length && slots[slot] == null) {
      slots[slot] = id;
    } else {
      waiting.add(id);
    }
  }
  for (final id in waiting) {
    final open = slots.indexOf(null);
    if (open < 0) break;
    slots[open] = id;
  }
  return slots;
}

/// The positions after moving player [id] to [slot]. Whoever stood there swaps
/// places with them.
Map<String, int> movedInLineUp(List<String?> lineUp, String id, int slot) {
  final next = [...lineUp];
  final from = next.indexOf(id);
  if (from >= 0) next[from] = next[slot];
  next[slot] = id;
  return {
    for (var i = 0; i < next.length; i++)
      if (next[i] != null) next[i]!: i,
  };
}
