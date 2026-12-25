import 'package:flutter/material.dart';

import '../../app/controllers/app_controller.dart';
import '../game_people.dart';
import '../models/game.dart';
import 'avatar_widget.dart';
import 'court_diagram.dart';

/// [game]'s line-up on a small court, for a card.
class GameCourt extends StatelessWidget {
  const GameCourt({super.key, required this.game, this.size = const Size(168, 122)});
  final Game game;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final (:players, :mine) = courtOf(game, AppController.to);
    return MiniCourt(players: players, mine: mine, slotCount: game.total, size: size);
  }
}

/// The photos of everyone in [game], for beside its small court, where the
/// players have no faces to know them by.
class GamePhotos extends StatelessWidget {
  const GamePhotos({super.key, required this.game, required this.edge});
  final Game game;

  /// The colour of the card, which keeps the photos apart.
  final Color edge;

  @override
  Widget build(BuildContext context) {
    final players = courtOf(game, AppController.to).players;
    final slots = players.keys.toList()..sort();
    // Smaller when there is little room.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        height: 30,
        width: slots.isEmpty ? 0 : 30 + (slots.length - 1) * 24,
        child: Stack(
          children: [
            for (final (i, slot) in slots.indexed)
              Positioned(
                left: i * 24,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(color: edge, shape: BoxShape.circle),
                  child: AvatarWidget(player: players[slot]!, size: 26),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
