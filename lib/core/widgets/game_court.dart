import 'package:flutter/material.dart';

import '../../app/controllers/app_controller.dart';
import '../game_people.dart';
import '../models/game.dart';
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
