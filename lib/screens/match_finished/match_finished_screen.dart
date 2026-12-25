import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../app/controllers/app_controller.dart';
import '../../core/game_people.dart';
import '../../core/scene/pictures.dart';
import '../../core/theme/tokens.dart';
import '../../core/mock_data.dart';
import '../../core/models/game.dart';
import '../../core/models/game_time.dart';
import '../../core/models/player.dart';
import '../../core/widgets/avatar_widget.dart';
import '../../core/widgets/chip_widget.dart';
import '../../core/widgets/court_diagram.dart';
import '../../core/widgets/raised.dart';
import '../../app/routes.dart' show Routes;

// ─── Controller ───────────────────────────────────────────────────────────────

class MatchFinishedController extends GetxController {
  final step       = 1.obs; // 1=winner 2=rate 3=summary
  final winnerTeam = ''.obs; // 'A' | 'B' | 'draw'
  // playerId → list of tag strings given
  final ratings    = <String, List<String>>{}.obs;

  static const _rateTags = [
    'Great rallies', 'Sharp serves', 'Strong net',
    'Good teamwork', 'Tactical', 'Consistent',
    'Fun to play', 'Clean lobs', 'Hard hitter',
  ];

  List<String> tagsFor(String uid) => ratings[uid] ?? [];

  void toggleTag(String uid, String tag) {
    final current = List<String>.from(ratings[uid] ?? []);
    if (current.contains(tag)) {
      current.remove(tag);
    } else {
      current.add(tag);
    }
    ratings[uid] = current;
  }

  void next() {
    if (step.value < 3) step.value++;
  }

  /// 'A' is the far side of the court, 'B' the near one.
  static String teamOf(int slot) => slot.isEven ? 'A' : 'B';

  Future<void> setWinner(String team) async {
    if (winnerTeam.value.isNotEmpty) return; // already choosing
    winnerTeam.value = team;
    HapticFeedback.mediumImpact();
    // Long enough to see the winners jump.
    if (team != 'draw') await Future.delayed(const Duration(milliseconds: 1300));
    if (!isClosed) next();
  }

  bool won(int? mySlot) => mySlot != null && winnerTeam.value == teamOf(mySlot);

  // XP earned: base 50, +10 per win
  int xpEarned(int? mySlot) => won(mySlot) ? 60 : 50;

  // New mock level after match
  double get newLevel => (kMe.level + 0.1).clamp(0, 10);
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class MatchFinishedScreen extends StatelessWidget {
  const MatchFinishedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(MatchFinishedController());
    // Accept either a Game or use the first confirmed game
    final game = (Get.arguments as Game?) ??
        kGames.firstWhereOrNull((g) => g.playerIds.contains(kMe.id)) ??
        kGames.first;

    return Scaffold(
      backgroundColor: AppColors.blue900,
      body: Obx(() => AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero).animate(anim),
            child: child,
          ),
        ),
        child: switch (ctrl.step.value) {
          2 => _RateStep(ctrl: ctrl, game: game, key: const ValueKey(2)),
          3 => _SummaryStep(ctrl: ctrl, game: game, key: const ValueKey(3)),
          _ => _WinnerStep(ctrl: ctrl, game: game, key: const ValueKey(1)),
        },
      )),
    );
  }
}

// ─── Step 1: Who won ─────────────────────────────────────────────────────────

class _WinnerStep extends StatefulWidget {
  const _WinnerStep({super.key, required this.ctrl, required this.game});
  final MatchFinishedController ctrl;
  final Game game;

  @override
  State<_WinnerStep> createState() => _WinnerStepState();
}

class _WinnerStepState extends State<_WinnerStep> {
  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl, game = widget.game;
    final (:players, :mine) = courtOf(game, AppController.to);
    String names(int side) => [
          for (final slot in [side, side + 2])
            if (players[slot] case final player?)
              slot == mine ? 'You' : player.name.split(' ').first,
        ].join(', ');

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, 0.2),
          radius: 0.9,
          colors: [Color(0xFF35509F), AppColors.blue900],
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: FallingBalls()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, area) => SingleChildScrollView(
                clipBehavior: Clip.none,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: area.maxHeight, minWidth: area.maxWidth),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Column(
                        children: [
                          TurningTrophy(
                            size: Size(200, (area.maxHeight * .24).clamp(110, 200)),
                            shine: true,
                          ),
                          const SizedBox(height: 6),
                          Text('Match over!', style: AppFonts.display(33, color: Colors.white, letterSpacing: -0.8)),
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              '${game.club} · ${GameTime.dayLabel(game)}',
                              textAlign: TextAlign.center,
                              style: AppFonts.body(13, color: Colors.white.withOpacity(0.82)),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('Who won? Tap a side of the court',
                              textAlign: TextAlign.center,
                              style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w600)),
                        ],
                      ),
                      Obx(() => CourtDiagram(
                            height: (area.maxHeight * .42).clamp(220, 360),
                            slotAssignments: players,
                            slotCount: game.total,
                            mine: mine,
                            labels: {if (mine != null) mine: 'You'},
                            lamps: false,
                            litSide: switch (ctrl.winnerTeam.value) { 'A' => 0, 'B' => 1, _ => null },
                            onSide: (side) => ctrl.setWinner(MatchFinishedController.teamOf(side)),
                          )),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                        child: Column(
                          children: [
                            Obx(() => Row(
                                  children: [
                                    for (final side in [0, 1]) ...[
                                      if (side == 1) const SizedBox(width: 12),
                                      Expanded(
                                        child: _TeamButton(
                                          team: MatchFinishedController.teamOf(side),
                                          names: names(side),
                                          chosen: ctrl.winnerTeam.value ==
                                              MatchFinishedController.teamOf(side),
                                          onTap: ctrl.setWinner,
                                        ),
                                      ),
                                    ],
                                  ],
                                )),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => ctrl.setWinner('draw'),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                child: Text(
                                  'It was a draw',
                                  style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamButton extends StatelessWidget {
  const _TeamButton({
    required this.team,
    required this.names,
    required this.chosen,
    required this.onTap,
  });
  final String team, names;
  final bool chosen;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final color = chosen ? AppColors.ink : Colors.white;
    return Raised(
      onTap: () => onTap(team),
      color: chosen ? AppColors.ball : AppColors.blue800,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            Text('Team $team', style: AppFonts.display(15, color: color)),
            Text(
              names,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.body(11, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Step 2: Rate players ─────────────────────────────────────────────────────

class _RateStep extends StatelessWidget {
  const _RateStep({super.key, required this.ctrl, required this.game});
  final MatchFinishedController ctrl;
  final Game game;

  @override
  Widget build(BuildContext context) {
    final others = game.playerIds
        .where((id) => id != kMe.id)
        .map(playerById)
        .whereType<Player>()
        .toList();
    final bottom = MediaQuery.of(context).padding.bottom;

    return SafeArea(
      child: Column(
        children: [
          _StepHeader(step: 2, title: 'Rate your team'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              children: [
                Text(
                  'Tap words that describe each player',
                  style: AppFonts.body(13, color: Colors.white.withOpacity(0.50)),
                ),
                const SizedBox(height: 20),
                ...others.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: _PlayerRater(player: p, ctrl: ctrl),
                )),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, bottom + 16),
            child: _PrimaryBtn(label: 'See summary', onTap: ctrl.next),
          ),
        ],
      ),
    );
  }
}

class _PlayerRater extends StatelessWidget {
  const _PlayerRater({required this.player, required this.ctrl});
  final Player player;
  final MatchFinishedController ctrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AvatarWidget(player: player, size: 36),
            const SizedBox(width: 10),
            Flexible(
              child: Text(player.name, style: AppFonts.body(14, color: Colors.white, weight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            LevelBadge(levelKey: player.tier),
          ],
        ),
        const SizedBox(height: 12),
        Obx(() {
          final selected = ctrl.tagsFor(player.id);
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: MatchFinishedController._rateTags.map((tag) {
              final active = selected.contains(tag);
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  ctrl.toggleTag(player.id, tag);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: active ? AppColors.ball : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(kBorderRadiusPill),
                    border: Border.all(
                      color: active ? AppColors.ball : Colors.white.withOpacity(0.14),
                    ),
                  ),
                  child: Text(
                    tag,
                    style: AppFonts.body(12,
                      color: active ? AppColors.ink : Colors.white.withOpacity(0.70),
                      weight: active ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        }),
      ],
    );
  }
}

// ─── Step 3: Summary ─────────────────────────────────────────────────────────

class _SummaryStep extends StatelessWidget {
  const _SummaryStep({super.key, required this.ctrl, required this.game});
  final MatchFinishedController ctrl;
  final Game game;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final mySlot = courtOf(game, AppController.to).mine;
    final isWinner = ctrl.won(mySlot);
    final isDraw = ctrl.winnerTeam.value == 'draw';
    final level = levelByKey(kMe.tier);

    return SafeArea(
      child: Column(
        children: [
          _StepHeader(step: 3, title: 'Match summary'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              children: [
                // Result banner
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDraw
                          ? [AppColors.blue800, AppColors.blue700]
                          : isWinner
                              ? [const Color(0xFF1A7A45), const Color(0xFF13B07B)]
                              : [const Color(0xFF7A1A1A), const Color(0xFFB04040)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Text(
                        isDraw ? '🤝' : isWinner ? '🏆' : '💪',
                        style: const TextStyle(fontSize: 40),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isDraw ? 'Draw' : isWinner ? 'You won!' : 'Tough match',
                              style: AppFonts.display(22, color: Colors.white, letterSpacing: -0.4),
                            ),
                            Text(
                              isDraw
                                  ? 'A well-fought tie'
                                  : isWinner
                                      ? 'Great performance on the court'
                                      : 'Keep going — improvement takes time',
                              style: AppFonts.body(12, color: Colors.white.withOpacity(0.65), height: 1.3),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // XP gained
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.10)),
                  ),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('XP EARNED', style: AppFonts.mono(9, color: Colors.white.withOpacity(0.40), letterSpacing: 0.6)),
                          const SizedBox(height: 4),
                          Text('+${ctrl.xpEarned(mySlot)} XP', style: AppFonts.display(28, color: AppColors.ball, letterSpacing: -0.5)),
                        ],
                      ),
                      const Spacer(),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('NEW LEVEL', style: AppFonts.mono(9, color: Colors.white.withOpacity(0.40), letterSpacing: 0.6)),
                          const SizedBox(height: 4),
                          Text('${ctrl.newLevel.toStringAsFixed(1)}', style: AppFonts.display(28, color: Colors.white, letterSpacing: -0.5)),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Progress bar
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          LevelBadge(levelKey: kMe.tier),
                          const Spacer(),
                          Text(
                            '${ctrl.newLevel.toStringAsFixed(1)} / ${level.rangeMax.toStringAsFixed(1)}',
                            style: AppFonts.mono(10, color: Colors.white.withOpacity(0.45)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ((ctrl.newLevel - level.rangeMin) /
                              (level.rangeMax - level.rangeMin)).clamp(0.0, 1.0),
                          backgroundColor: Colors.white.withOpacity(0.10),
                          valueColor: const AlwaysStoppedAnimation<Color>(AppColors.ball),
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Ratings given
                if (ctrl.ratings.isNotEmpty) ...[
                  Text('Your ratings', style: AppFonts.display(15, color: Colors.white, letterSpacing: -0.3)),
                  const SizedBox(height: 12),
                  ...ctrl.ratings.entries.map((e) {
                    final p = playerById(e.key);
                    if (p == null || e.value.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _SummaryRatingRow(player: p, tags: e.value),
                    );
                  }),
                ],
              ],
            ),
          ),

          Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, bottom + 16),
            child: _PrimaryBtn(
              label: 'Back to home',
              onTap: () => Get.offAllNamed(Routes.home),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRatingRow extends StatelessWidget {
  const _SummaryRatingRow({required this.player, required this.tags});
  final Player player;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AvatarWidget(player: player, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            spacing: 6, runSpacing: 6,
            children: tags.map((t) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.ball.withOpacity(0.15),
                borderRadius: BorderRadius.circular(kBorderRadiusPill),
              ),
              child: Text(t, style: AppFonts.body(11, color: AppColors.ball, weight: FontWeight.w600)),
            )).toList(),
          ),
        ),
      ],
    );
  }
}

// ─── Shared step header ───────────────────────────────────────────────────────

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.title});
  final int step;
  final String title;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, top + 12, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('STEP $step OF 3', style: AppFonts.mono(10, color: Colors.white.withOpacity(0.40), letterSpacing: 0.7)),
            ],
          ),
          const SizedBox(height: 8),
          Text(title, style: AppFonts.display(26, color: Colors.white, letterSpacing: -0.5)),
          const SizedBox(height: 12),
          BallBar(value: step / 3, steps: 3),
        ],
      ),
    );
  }
}

// ─── Primary button ───────────────────────────────────────────────────────────

class _PrimaryBtn extends StatelessWidget {
  const _PrimaryBtn({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Raised(
      onTap: onTap,
      color: AppColors.ball,
      radius: 17,
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: SizedBox(
        width: double.infinity,
        child: Center(
          child: Text(label, style: AppFonts.body(16, color: AppColors.ink, weight: FontWeight.w700)),
        ),
      ),
    );
  }
}
