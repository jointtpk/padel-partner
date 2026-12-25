import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../models/game.dart';
import '../models/game_time.dart';
import 'chip_widget.dart';
import 'game_court.dart';
import 'level_badge.dart';
import 'raised.dart';

export '../game_people.dart' show lineUpPlayer;

class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.game,
    required this.onTap,
    this.cardStyle = 'sticker',
  });

  final Game game;
  final VoidCallback onTap;
  final String cardStyle; // 'sticker' | 'glass' | 'solid'

  @override
  Widget build(BuildContext context) {
    final (color, dark) = switch (cardStyle) {
      'glass' => (AppColors.blue800, true),
      'solid' => (AppColors.ink, true),
      _ => (Colors.white, false),
    };
    return Raised(
      onTap: onTap,
      color: color,
      radius: 22,
      padding: const EdgeInsets.all(16),
      child: _CardBody(game: game, color: color, dark: dark),
    );
  }
}

// ─── Shared card body ─────────────────────────────────────────────────────────
class _CardBody extends StatelessWidget {
  const _CardBody({required this.game, required this.color, required this.dark});
  final Game game;
  final Color color;
  final bool dark;

  Color get _fg => dark ? Colors.white : AppColors.ink;
  Color get _fgSub => dark ? Colors.white.withOpacity(0.65) : AppColors.ink.withOpacity(0.60);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top row: chips
        Row(
          children: [
            if (game.hot) ...[
              PPChip(variant: ChipVariant.hot, child: Text('Filling fast', style: AppFonts.body(10, color: Colors.white, weight: FontWeight.w600))),
              const SizedBox(width: 6),
            ],
            PPChip(
              variant: dark ? ChipVariant.defaultStyle : ChipVariant.ghost,
              child: Text(game.vibe, style: AppFonts.body(10, color: dark ? Colors.white : AppColors.ink, weight: FontWeight.w600)),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Club name
        Text(
          game.club,
          style: AppFonts.display(22, color: _fg, letterSpacing: -0.44),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          '${game.area} · ${game.court}',
          style: AppFonts.body(12, color: _fgSub),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),

        // When, beside the court with who is in
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(GameTime.dayLabel(game), style: AppFonts.display(13, color: _fg)),
                  Text('${game.time} · ${game.duration}', style: AppFonts.body(11, color: _fgSub)),
                  const SizedBox(height: 8),
                  LevelBadge(levelKey: game.levelKey),
                  const SizedBox(height: 8),
                  GamePhotos(game: game, edge: color),
                ],
              ),
            ),
            GameCourt(game: game),
          ],
        ),
        const SizedBox(height: 4),

        // Price + spots
        Row(
          children: [
            // Smaller when there is little room
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(TextSpan(
                  text: 'Rs ${game.price.toLocaleString()}',
                  style: AppFonts.display(16, color: dark ? AppColors.ball : AppColors.blue800),
                  children: [
                    TextSpan(text: ' per head', style: AppFonts.mono(9, color: _fgSub, letterSpacing: 0.08)),
                  ],
                )),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${game.total - game.spots}/${game.total}',
              style: AppFonts.mono(11, color: _fgSub),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: game.spots > 0
                    ? AppColors.ball.withOpacity(dark ? 0.15 : 0.45)
                    : (dark ? Colors.white.withOpacity(0.08) : AppColors.mist),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                game.spots > 0 ? '${game.spots} LEFT' : 'FULL',
                style: AppFonts.mono(10,
                  color: game.spots > 0
                      ? (dark ? AppColors.ball : AppColors.ink)
                      : _fgSub,
                  weight: FontWeight.w700,
                  letterSpacing: 0.08,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// Helper: format int as comma-separated string (e.g. 1200 → '1,200')
extension _IntFormat on int {
  String toLocaleString() {
    final s = toString();
    final result = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) result.write(',');
      result.write(s[i]);
    }
    return result.toString();
  }
}
