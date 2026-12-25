import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/services/plan_service.dart';
import '../../core/widgets/plan_limit_sheet.dart';
import '../../core/proper_case.dart';
import '../../core/theme/tokens.dart';
import '../../core/mock_data.dart';
import '../../core/models/game.dart';
import '../../core/models/game_time.dart';
import '../../core/models/player.dart';
import '../../core/services/identity_service.dart';
import '../../core/widgets/avatar_widget.dart';
import '../../core/widgets/chip_widget.dart';
import '../../core/widgets/court_diagram.dart';
import '../../core/widgets/friend_button.dart';
import '../../core/widgets/game_card.dart' show lineUpPlayer;
import '../../core/widgets/safety_menu.dart';
import '../../core/widgets/share_game_sheet.dart';
import '../../core/widgets/verified_tick.dart';
import '../../app/controllers/app_controller.dart';
import '../../app/routes.dart' show Routes;
import '../../core/navigation.dart';
import '../../core/messages.dart';

// ─── Screen ───────────────────────────────────────────────────────────────────

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  // Read once: Get.arguments changes when another screen opens on top.
  final _opened = Get.arguments as Game;

  @override
  Widget build(BuildContext context) =>
      // Follows the game, so approved players and edits show while it's open.
      Obx(() => _page(context, AppController.to.latestGame(_opened)));

  Widget _page(BuildContext context, Game game) {
    final store = AppController.to;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              _HeroSliver(game: game),
              SliverToBoxAdapter(child: _CourtSection(game: game)),
              SliverToBoxAdapter(child: _InfoGrid(game: game)),
              SliverToBoxAdapter(child: _PlayersSection(game: game, store: store)),
              SliverToBoxAdapter(child: _HostSection(game: game, store: store)),
              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          ),
          // Back button
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            child: _BackBtn(),
          ),
          // Nothing to invite people to once the game has started
          if (!GameTime.hasStarted(game))
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              right: 16,
              child: _ShareBtn(game: game, store: store),
            ),
          // Sticky CTA
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: _StickyCtaBar(game: game, store: store),
          ),
        ],
      ),
    );
  }
}

// ─── Hero sliver ─────────────────────────────────────────────────────────────

class _HeroSliver extends StatelessWidget {
  const _HeroSliver({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.blue900, AppColors.blue850],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 68, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chips row
            Row(
              children: [
                if (game.hot) ...[
                  PPChip(
                    variant: ChipVariant.hot,
                    child: Text('Filling fast', style: AppFonts.body(10, color: Colors.white, weight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                ],
                PPChip(
                  variant: ChipVariant.defaultStyle,
                  child: Text(game.vibe, style: AppFonts.body(10, color: Colors.white, weight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Club name
            Text(
              game.club,
              style: AppFonts.display(28, color: Colors.white, letterSpacing: -0.6),
            ),
            const SizedBox(height: 4),
            Text(
              '${game.area} · ${game.court}',
              style: AppFonts.body(13, color: Colors.white.withOpacity(0.65)),
            ),
            const SizedBox(height: 20),
            // Stats row
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _HeroStat(label: GameTime.dayLabel(game), sub: game.time),
                      _HeroStat(label: game.duration.replaceAll(' min', ''), sub: 'min'),
                      if (_hasWeather(game)) _HeroStat(label: game.weather, sub: ''),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Rs ${_fmt(game.price)}',
                      style: AppFonts.display(20, color: AppColors.ball),
                    ),
                    Text('per head', style: AppFonts.mono(9, color: Colors.white.withOpacity(0.50))),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Level badge + spots
            Row(
              children: [
                LevelBadge(levelKey: game.levelKey),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: game.spots > 0
                        ? AppColors.ball.withOpacity(0.15)
                        : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(kBorderRadiusPill),
                  ),
                  child: Text(
                    game.spots > 0 ? '${game.spots} spot${game.spots == 1 ? '' : 's'} left' : 'FULL',
                    style: AppFonts.mono(10,
                      color: game.spots > 0 ? AppColors.ball : Colors.white.withOpacity(0.55),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Outdoor games carry a dash until there is a forecast to show.
bool _hasWeather(Game g) => g.weather.isNotEmpty && g.weather != '—';

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.sub});
  final String label;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(label, style: AppFonts.display(13, color: Colors.white)),
          if (sub.isNotEmpty)
            Text(sub, style: AppFonts.mono(9, color: Colors.white.withOpacity(0.50))),
        ],
      ),
    );
  }
}

/// The player behind [id] in [game]'s line-up. The host's id is `'me'` in every
/// game, so without a snapshot only the host's own phone knows who that is.
Player? _playerInGame(Game game, String id, AppController store) {
  if (id == IdentityService.instance.cached) return store.currentUser.value;
  if (id == game.hostId && game.hostSnapshot == null) {
    return store.hostedGames.any((g) => g.id == game.id)
        ? store.currentUser.value
        : null;
  }
  return lineUpPlayer(game, id);
}

// ─── Court diagram section ────────────────────────────────────────────────────

class _CourtSection extends StatelessWidget {
  const _CourtSection({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final store = AppController.to;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('Line-up', style: AppFonts.display(16, color: AppColors.ink, letterSpacing: -0.3)),
              const Spacer(),
              Obx(() {
                final myUid = IdentityService.instance.cached;
                final amLocalHost = store.hostedGames.any((g) => g.id == game.id);
                final isHost = (game.hostUid != null && game.hostUid == myUid) ||
                    (game.hostUid == null && amLocalHost);
                if (!isHost) return const SizedBox.shrink();
                return Text(
                  'Tap a slot to assign a player',
                  style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.45), letterSpacing: 0.3),
                );
              }),
            ],
          ),
          const SizedBox(height: 12),
          Obx(() {
            final lineUp = store.courtLineUp(game);
            final assignments = <int, Player>{};
            final friendButtons = <int, Widget>{};
            final myUid = IdentityService.instance.cached;
            final amLocalHost = store.hostedGames.any((g) => g.id == game.id);
            for (var slot = 0; slot < lineUp.length; slot++) {
              final id = lineUp[slot];
              final p = id == null ? null : _playerInGame(game, id, store);
              if (p == null) continue;
              assignments[slot] = p;
              final isHostSlot = id == game.hostId;
              final uid = isHostSlot ? game.hostUid : id;
              final isMe = uid == myUid || (isHostSlot && amLocalHost);
              if (uid != null && !isMe) {
                friendButtons[slot] =
                    FriendButton(uid: uid, name: p.name, compact: true);
              }
            }
            final isHost = (game.hostUid != null && game.hostUid == myUid) ||
                (game.hostUid == null && amLocalHost);
            return CourtDiagram(
              slotAssignments: assignments,
              slotCount: lineUp.length,
              badges: friendButtons,
              // Only the host can shuffle the line-up — every other viewer
              // gets a read-only diagram.
              onClaimSlot: isHost
                  ? (slot) async {
                      HapticFeedback.lightImpact();
                      await _showSlotPicker(
                        context: context,
                        game: game,
                        slot: slot,
                        store: store,
                      );
                    }
                  : null,
            );
          }),
        ],
      ),
    );
  }

  /// Opens a bottom sheet listing every player in the line-up so the host
  /// can place one of them on [slot], swapping with whoever is there.
  Future<void> _showSlotPicker({
    required BuildContext context,
    required Game game,
    required int slot,
    required AppController store,
  }) async {
    final players = <({String uid, Player player})>[];
    for (final uid in game.playerIds) {
      final p = _playerInGame(game, uid, store);
      if (p != null) players.add((uid: uid, player: p));
    }
    final lineUp = store.courtLineUp(game);

    await Get.bottomSheet(
      Container(
        decoration: const BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20, 16, 20, 20 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.ink.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Assign player to position ${slot + 1}',
                style: AppFonts.display(18, color: AppColors.ink, letterSpacing: -0.3)),
            const SizedBox(height: 4),
            Text('Pick a confirmed player from the line-up.',
                style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55))),
            const SizedBox(height: 16),
            if (players.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No confirmed players yet. Approve a request first.',
                  style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.55)),
                ),
              )
            else
              ...players.map((row) {
                final placedSlot = lineUp.indexOf(row.uid);
                final isOnThisSlot = placedSlot == slot;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    onTap: () {
                      if (isOnThisSlot) {
                        Navigator.of(context).pop();
                        return;
                      }
                      store.setCourtPosition(game, row.uid, slot);
                      Navigator.of(context).pop();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isOnThisSlot ? AppColors.ball : AppColors.line,
                          width: isOnThisSlot ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          AvatarWidget(player: row.player, size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(row.player.name,
                                    style: AppFonts.body(14, color: AppColors.ink, weight: FontWeight.w700)),
                                if (placedSlot >= 0)
                                  Text(
                                    isOnThisSlot
                                        ? 'Currently in this slot'
                                        : 'Currently in slot ${placedSlot + 1}',
                                    style: AppFonts.body(11, color: AppColors.ink.withOpacity(0.50)),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            isOnThisSlot ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                            color: isOnThisSlot ? AppColors.ball : AppColors.ink.withOpacity(0.40),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }
}

// ─── Info grid ────────────────────────────────────────────────────────────────

class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Details', style: AppFonts.display(16, color: AppColors.ink, letterSpacing: -0.3)),
          const SizedBox(height: 12),
          IntrinsicHeight(child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _InfoTile(icon: Icons.calendar_today_rounded, label: 'Date', value: '${GameTime.dayLabel(game)}, ${game.time}')),
              const SizedBox(width: 10),
              Expanded(child: _InfoTile(icon: Icons.timer_outlined, label: 'Duration', value: game.duration)),
            ],
          )),
          const SizedBox(height: 10),
          IntrinsicHeight(child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _hasWeather(game)
                  ? _InfoTile(icon: Icons.wb_sunny_outlined, label: 'Weather', value: game.weather)
                  : _InfoTile(icon: Icons.sports_tennis_rounded, label: 'Court', value: game.court)),
              const SizedBox(width: 10),
              Expanded(child: _InfoTile(
                icon: game.autoApprove ? Icons.bolt_rounded : Icons.how_to_reg_outlined,
                label: 'Entry',
                value: game.autoApprove ? 'Auto-approve' : 'Host approves',
              )),
            ],
          )),
          if (game.totalCost != null) ...[
            const SizedBox(height: 10),
            _InfoTile(icon: Icons.payments_outlined, label: 'Total court cost', value: 'Rs ${_fmt(game.totalCost!)}'),
          ],
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.blue800, size: 24),
          const SizedBox(height: 6),
          Text(label, style: AppFonts.mono(9, color: AppColors.ink.withOpacity(0.45), letterSpacing: 0.4)),
          const SizedBox(height: 2),
          Text(value, style: AppFonts.body(13, color: AppColors.ink, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ─── Players section ──────────────────────────────────────────────────────────

class _PlayersSection extends StatelessWidget {
  const _PlayersSection({required this.game, required this.store});
  final Game game;
  final AppController store;

  @override
  Widget build(BuildContext context) {
    final myUid = IdentityService.instance.cached;
    final amLocalHost = store.hostedGames.any((g) => g.id == game.id);
    // List of (player, isHost, isMe) records so the row can correctly
    // tag the HOST badge using the *source* id, not the resolved player's
    // own id (which is `'me'` for both host-slot and self-slot rendering).
    final rows = <({String? uid, Player player, bool isHost, bool isMe})>[];
    for (final id in game.playerIds) {
      final isHostSlot = id == game.hostId;
      final isMeSlot = id == myUid;
      final p = _playerInGame(game, id, store);
      if (p != null) {
        rows.add((uid: isHostSlot ? game.hostUid : id, player: p, isHost: isHostSlot, isMe: isMeSlot || (isHostSlot && amLocalHost)));
      }
    }
    // Old app versions could save a total smaller than the number of players.
    final emptyCount = max(0, game.total - rows.length);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Players', style: AppFonts.display(16, color: AppColors.ink, letterSpacing: -0.3)),
          const SizedBox(height: 12),
          ...rows.map((r) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PlayerRow(
              uid: r.uid,
              player: r.player,
              isHost: r.isHost,
              isMeOverride: r.isMe,
              store: store,
            ),
          )),
          ...List.generate(emptyCount, (i) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _EmptyPlayerRow(number: rows.length + i + 1),
          )),
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.player,
    required this.isHost,
    required this.store,
    this.uid,
    this.isMeOverride = false,
  });
  /// Cross-device uid, or null for legacy games without a host uid.
  final String? uid;
  final Player player;
  final bool isHost;
  final AppController store;
  /// Override for "is this me?" decided by the caller using the slot id.
  /// We can't infer it from `player.id == kMe.id` because both the host
  /// slot and the self slot resolve to a Player with `id == 'me'`.
  final bool isMeOverride;

  @override
  Widget build(BuildContext context) {
    final isMe = isMeOverride;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          AvatarWidget(player: player, size: 44),
          const SizedBox(width: 12),
          // The menu and the friend button each share a line with something
          // short, so the name and username have room on small phones.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(player.name,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.body(14, color: AppColors.ink, weight: FontWeight.w600)),
                          ),
                          if (player.isPro) ...[
                            const SizedBox(width: 5),
                            const VerifiedTick(size: 13),
                          ],
                          if (isHost) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.blue50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('HOST', style: AppFonts.mono(8, color: AppColors.blue800, letterSpacing: 0.5)),
                            ),
                          ],
                          if (isMe) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.ball.withOpacity(0.20),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('YOU', style: AppFonts.mono(8, color: AppColors.ink, letterSpacing: 0.5)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!isMe && uid != null) SafetyMenuButton(uid: uid!, name: player.name),
                  ],
                ),
                Text(player.handle,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.body(11, color: AppColors.ink.withOpacity(0.45))),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    LevelBadge(levelKey: player.tier),
                    if (!isMe && uid != null) FriendButton(uid: uid!, name: player.name),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPlayerRow extends StatelessWidget {
  const _EmptyPlayerRow({required this.number});
  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line, style: BorderStyle.solid),
      ),
      child: Row(
        children: [
          const EmptySlotWidget(size: 44),
          const SizedBox(width: 12),
          Text(
            'Open spot #$number',
            style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.35)),
          ),
        ],
      ),
    );
  }
}

// ─── Host section ─────────────────────────────────────────────────────────────

class _HostSection extends StatelessWidget {
  const _HostSection({required this.game, required this.store});
  final Game game;
  final AppController store;

  @override
  Widget build(BuildContext context) {
    // Prefer the host snapshot embedded in the game (correct on any device).
    // Only fall back to local kMe when *we* are the host of this game —
    // never use `playerById(hostId)` blindly because hostId is `'me'` for
    // every game and would falsely show the joiner's profile as the host
    // on legacy games that lack a snapshot.
    final amLocalHost = store.hostedGames.any((g) => g.id == game.id);
    final host = game.hostSnapshot ?? (amLocalHost ? store.currentUser.value : null);
    if (host == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hosted by', style: AppFonts.display(16, color: AppColors.ink, letterSpacing: -0.3)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                AvatarWidget(player: host, size: 52, ring: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(host.name,
                                          style: AppFonts.display(16, color: AppColors.ink, letterSpacing: -0.2),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    if (host.isPro) ...[
                                      const SizedBox(width: 6),
                                      const VerifiedTick(size: 14),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(host.handle,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.50))),
                              ],
                            ),
                          ),
                          // The snapshot's own id is 'me' for every host.
                          if (!amLocalHost && game.hostUid != null) ...[
                            const SizedBox(width: 10),
                            FriendButton(uid: game.hostUid!, name: host.name),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          LevelBadge(levelKey: host.tier),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              gamesPlayed(host.games),
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.45)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Back button ──────────────────────────────────────────────────────────────

class _BackBtn extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const PageBackButton();
  }
}

// ─── Share button ─────────────────────────────────────────────────────────────

class _ShareBtn extends StatelessWidget {
  const _ShareBtn({required this.game, required this.store});
  final Game game;
  final AppController store;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showShareGameSheet(
        game,
        isHost: store.hostedGames.any((g) => g.id == game.id),
      ),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.ball,
          borderRadius: BorderRadius.circular(kBorderRadiusPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.ios_share_rounded, color: AppColors.ink, size: 18),
            const SizedBox(width: 7),
            Text('Share', style: AppFonts.body(13, color: AppColors.ink, weight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ─── Sticky CTA bar ───────────────────────────────────────────────────────────

class _StickyCtaBar extends StatelessWidget {
  const _StickyCtaBar({required this.game, required this.store});
  final Game game;
  final AppController store;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Obx(() {
      final status = store.getBookingStatus(game.id);
      // Cross-device host check: prefer the Firebase/sync UID stamped on
      // the game (set in AppController.addHostedGame). Only fall back to
      // local presence in `hostedGames` when no uid is available — using
      // `hostId == 'me'` directly is unsafe because every user's kMe.id is
      // 'me' and would falsely flag joiners as the host.
      final myUid = IdentityService.instance.cached;
      final amLocalHost = store.hostedGames.any((g) => g.id == game.id);
      final isHosting = (game.hostUid != null && game.hostUid == myUid) ||
          (game.hostUid == null && amLocalHost);

      return Container(
        padding: EdgeInsets.fromLTRB(20, 14, 20, bottom + 14),
        decoration: BoxDecoration(
          color: AppColors.paper,
          border: Border(top: BorderSide(color: AppColors.line)),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withOpacity(0.06),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: _ctaContent(status, isHosting),
      );
    });
  }

  Widget _ctaContent(String status, bool isHosting) {
    final hasStarted = GameTime.hasStarted(game);

    if (isHosting) {
      // The host can edit the game any time before it starts. Past the
      // start, fields are locked because there's nothing meaningful to
      // change retroactively.
      final canEdit = !hasStarted;
      return Row(
        children: [
          if (canEdit) ...[
            Expanded(
              child: _CtaBtn(
                label: 'Edit',
                color: AppColors.mist,
                textColor: AppColors.ink,
                onTap: () => _openEditSheet(),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: canEdit ? 2 : 3,
            child: _CtaBtn(
              label: 'Manage requests',
              color: AppColors.ink,
              textColor: Colors.white,
              onTap: () => Get.toNamed(Routes.requests, arguments: game),
            ),
          ),
          const SizedBox(width: 10),
          _CtaBtn(
            label: 'Chat',
            color: AppColors.ball,
            textColor: AppColors.ink,
            onTap: () => Get.toNamed(Routes.chat, arguments: {'gameId': game.id, 'title': game.club}),
          ),
        ],
      );
    }

    // Joiners can't request to join after the start time has passed.
    // Confirmed bookings still get the chat shortcut.
    if (hasStarted && status != 'confirmed') {
      return _StaticBanner(
        title: 'Game has already started',
        body: 'You can no longer request to join.',
      );
    }

    switch (status) {
      case 'confirmed':
        return _CtaBtn(
          label: 'Open match chat',
          color: AppColors.ball,
          textColor: AppColors.ink,
          fullWidth: true,
          onTap: () => Get.toNamed(Routes.chat, arguments: {'gameId': game.id, 'title': game.club}),
        );

      case 'pending':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.mist,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text('Request sent', style: AppFonts.display(15, color: AppColors.ink, letterSpacing: -0.2)),
              const SizedBox(height: 2),
              Text('Waiting for host approval', style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55))),
            ],
          ),
        );

      default:
        if (game.spots == 0) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.mist,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text('Game is full', style: AppFonts.body(15, color: AppColors.ink.withOpacity(0.50), weight: FontWeight.w600)),
            ),
          );
        }
        if (store.joining.contains(game.id)) {
          return _CtaBtn(
            label: game.autoApprove ? 'Joining…' : 'Sending request…',
            color: AppColors.mist,
            textColor: AppColors.ink.withOpacity(0.55),
            fullWidth: true,
            onTap: null,
          );
        }
        return _CtaBtn(
          label: game.autoApprove ? 'Join game · Rs ${_fmt(game.price)}' : 'Request to join · Rs ${_fmt(game.price)}',
          color: AppColors.ink,
          textColor: Colors.white,
          fullWidth: true,
          onTap: () async {
            if (!PlanService.instance.allows(LimitedAction.join, game.id)) {
              showPlanLimitSheet(LimitedAction.join);
              return;
            }
            HapticFeedback.mediumImpact();
            final status = await store.requestJoin(game.id);
            if (status == null) return;
            if (status == 'confirmed') {
              Get.toNamed(Routes.join, arguments: game);
            } else {
              showMessage(
                '',
                '',
                titleText: Text('Request sent!', style: AppFonts.display(14, color: AppColors.ink)),
                messageText: Text('You\'ll be notified when the host approves.', style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
                backgroundColor: AppColors.ball,
                borderRadius: 14,
                margin: const EdgeInsets.all(16),
                duration: const Duration(seconds: 3),
              );
            }
          },
        );
    }
  }

  void _openEditSheet() {
    Get.bottomSheet(
      _EditGameSheet(game: game),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }
}

class _CtaBtn extends StatelessWidget {
  const _CtaBtn({
    required this.label,
    required this.color,
    required this.textColor,
    required this.onTap,
    this.fullWidth = false,
  });

  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onTap;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: fullWidth ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: AppFonts.body(15, color: textColor, weight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}

class _StaticBanner extends StatelessWidget {
  const _StaticBanner({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.mist,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(title,
              style: AppFonts.display(15, color: AppColors.ink, letterSpacing: -0.2)),
          const SizedBox(height: 2),
          Text(body,
              style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55))),
        ],
      ),
    );
  }
}

// ─── Edit game sheet ─────────────────────────────────────────────────────────
// Full host-editable view: club, location, court, vibe, schedule, cost, and
// open spots. Edits are allowed any time before the game starts; once it
// has started the Edit button is hidden by the CTA bar.

class _EditGameSheet extends StatefulWidget {
  const _EditGameSheet({required this.game});
  final Game game;

  @override
  State<_EditGameSheet> createState() => _EditGameSheetState();
}

class _EditGameSheetState extends State<_EditGameSheet> {
  static const _whens = ['Today', 'Tomorrow', 'Saturday', 'Sunday', 'Monday'];
  static const _vibes = ['Social', 'Competitive', 'Practice', 'Beginner-friendly'];
  static const _durations = [60, 90, 120];
  static const _courtTypes = ['Indoor', 'Outdoor'];

  late TextEditingController _clubCtrl;
  late String _city;
  late String _area;
  late TextEditingController _courtNameCtrl;
  late String _courtType;
  /// The game's day when the sheet opened, and the one picked in it.
  late final String _day = GameTime.dayLabel(widget.game);
  late String _when;
  late final List<String> _days = [
    if (!_whens.any((w) => w.toLowerCase() == _day.toLowerCase())) _day,
    ..._whens,
  ];
  late TimeOfDay _time;
  late int _duration;
  late int _spots;
  /// The host and everyone approved, who keep their places through an edit.
  late final int _joined = widget.game.playerIds.length.clamp(1, 4);
  int get _players => _spots + _joined;
  int get _minSpots => _joined > 1 ? 0 : 1;
  late String _vibe;
  late bool _autoApprove;
  late TextEditingController _totalCtrl;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final g = widget.game;
    _clubCtrl = TextEditingController(text: toProperCase(g.club));
    _city = kPkCities.firstWhere(
      (c) => c.toLowerCase() == _detectCity(g).toLowerCase(),
      orElse: () => kPkCities.first,
    );
    _area = (kPkAreas[_city] ?? const []).firstWhere(
      (a) => a.toLowerCase() == g.area.toLowerCase(),
      orElse: () => g.area,
    );
    final parts = g.court.split(' · ');
    _courtNameCtrl = TextEditingController(text: toProperCase(parts.first));
    _courtType = _courtTypes.firstWhere(
      (t) => parts.length > 1 && parts[1].toLowerCase() == t.toLowerCase(),
      orElse: () => g.weather.toLowerCase() == 'indoor' ? 'Indoor' : 'Outdoor',
    );
    _when = _days.firstWhere((w) => w.toLowerCase() == _day.toLowerCase());
    _time = _parseTime(g.time);
    _duration = int.tryParse(
            RegExp(r'\d+').firstMatch(g.duration)?.group(0) ?? '') ??
        60;
    _spots = g.spots.clamp(_minSpots, 4 - _joined);
    _vibe = _vibes.firstWhere(
      (v) => v.toLowerCase() == g.vibe.toLowerCase(),
      orElse: () => 'Social',
    );
    _autoApprove = g.autoApprove;
    _totalCtrl = TextEditingController(
        text: (g.totalCost ?? 0) > 0 ? g.totalCost.toString() : '');
  }

  /// Best-effort city detection: prefer the area's parent city in
  /// `kPkAreas`; fall back to `Karachi` when no mapping matches.
  String _detectCity(Game g) {
    for (final entry in kPkAreas.entries) {
      if (entry.value.any((a) => a.toLowerCase() == g.area.toLowerCase())) {
        return entry.key;
      }
    }
    return 'Karachi';
  }

  @override
  void dispose() {
    _clubCtrl.dispose();
    _courtNameCtrl.dispose();
    _totalCtrl.dispose();
    super.dispose();
  }

  TimeOfDay _parseTime(String s) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$').firstMatch(s.trim());
    if (m == null) return const TimeOfDay(hour: 18, minute: 0);
    var h = int.parse(m.group(1)!);
    final mm = int.parse(m.group(2)!);
    final period = m.group(3)!.toUpperCase();
    if (period == 'PM' && h < 12) h += 12;
    if (period == 'AM' && h == 12) h = 0;
    return TimeOfDay(hour: h, minute: mm);
  }

  String _formatTime(TimeOfDay t) {
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    final period = t.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$m $period';
  }

  int get _pricePerHead {
    final t = int.tryParse(_totalCtrl.text) ?? 0;
    return (t / _players).ceil();
  }

  Future<void> _save() async {
    if (_saving) return;
    final club = _clubCtrl.text.trim();
    final courtName = _courtNameCtrl.text.trim();
    if (club.isEmpty || courtName.isEmpty || _area.isEmpty) {
      showMessage(
        '',
        '',
        titleText: Text('Hold up',
            style: AppFonts.display(13, color: AppColors.ink)),
        messageText: Text('Club, area and court name are required.',
            style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7))),
        backgroundColor: AppColors.ball,
        borderRadius: 14,
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      );
      return;
    }
    final g = widget.game;
    final sameDay = _when.toLowerCase() == _day.toLowerCase();
    final sameTime = _formatTime(_time) == g.time;
    final startsAt = g.startsAt != null && sameDay
        ? (sameTime ? g.startsAt! : GameTime.sameDayAt(g.startsAt!, _time.hour, _time.minute))
        : GameTime.startOf(
            _when, _time.hour, _time.minute, DateTime.now()) ?? 0;
    if (!(sameDay && sameTime) &&
        startsAt <= DateTime.now().millisecondsSinceEpoch) {
      showMessage('Hold up 👋', 'That time has already passed.',
          backgroundColor: AppColors.ball,
          borderRadius: 14,
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2));
      return;
    }
    setState(() => _saving = true);
    HapticFeedback.lightImpact();
    // Someone may have joined since the sheet opened. They take an open spot.
    final latest = AppController.to.latestGame(widget.game);
    final joined = latest.playerIds.length;
    final total = _players < joined ? joined : _players;
    final updated = latest.copyWith(
      // A game without a start time only gets one when its time is changed.
      startsAt: sameDay && sameTime ? null : startsAt,
      club: club,
      area: _area,
      court: '$courtName · $_courtType',
      weather: _courtType == 'Indoor' ? 'Indoor' : '—',
      // The server tells everyone in the game when this text changes, so it
      // only does if the game really moves.
      when: startsAt == g.startsAt ? g.when : _when,
      time: _formatTime(_time),
      duration: '$_duration min',
      spots: total - joined,
      total: total,
      vibe: _vibe,
      autoApprove: _autoApprove,
      price: _pricePerHead,
      totalCost: int.tryParse(_totalCtrl.text) ?? widget.game.totalCost,
    );
    AppController.to.updateHostedGame(updated);
    if (mounted) Navigator.of(context).pop();
    showMessage(
      '',
      '',
      titleText: Text('Game updated', style: AppFonts.display(14, color: AppColors.ink)),
      messageText: Text('Your changes are saved.',
          style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
      backgroundColor: AppColors.ball,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        decoration: const BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.ink.withOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Text('Edit game', style: AppFonts.display(20, color: AppColors.ink, letterSpacing: -0.4)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Icon(Icons.close_rounded, color: AppColors.ink.withOpacity(0.50)),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Club name'),
                    const SizedBox(height: 8),
                    _SheetText(
                      controller: _clubCtrl,
                      hint: 'e.g. Padel Up Karachi',
                    ),
                    const SizedBox(height: 18),

                    _label('City'),
                    const SizedBox(height: 8),
                    _SheetDropdown<String>(
                      value: _city,
                      items: kPkCities,
                      label: (c) => c,
                      onChanged: (v) => setState(() {
                        _city = v ?? _city;
                        _area = (kPkAreas[_city] ?? const []).isNotEmpty
                            ? (kPkAreas[_city]!.first)
                            : '';
                      }),
                    ),
                    const SizedBox(height: 18),

                    _label('Area'),
                    const SizedBox(height: 8),
                    Builder(
                      builder: (_) {
                        final areas = kPkAreas[_city] ?? const <String>[];
                        return _SheetDropdown<String>(
                          value: areas.contains(_area) ? _area : null,
                          items: areas,
                          label: (a) => a,
                          hint: 'Select area',
                          onChanged: (v) => setState(() => _area = v ?? ''),
                        );
                      },
                    ),
                    const SizedBox(height: 18),

                    _label('Court name / number'),
                    const SizedBox(height: 8),
                    _SheetText(
                      controller: _courtNameCtrl,
                      hint: 'e.g. Court 2',
                    ),
                    const SizedBox(height: 18),

                    _label('Court type'),
                    const SizedBox(height: 8),
                    _Pills<String>(
                      values: _courtTypes,
                      labels: _courtTypes,
                      selected: _courtType,
                      onTap: (v) => setState(() => _courtType = v),
                    ),
                    const SizedBox(height: 18),

                    _label('Day'),
                    const SizedBox(height: 8),
                    _Pills<String>(
                      values: _days,
                      labels: _days,
                      selected: _when,
                      onTap: (v) => setState(() => _when = v),
                    ),
                    const SizedBox(height: 18),

                    _label('Start time'),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _time,
                        );
                        if (picked != null) setState(() => _time = picked);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Row(
                          children: [
                            Text(_formatTime(_time),
                                style: AppFonts.display(20, color: AppColors.ink, letterSpacing: -0.3)),
                            const Spacer(),
                            Icon(Icons.access_time_rounded, color: AppColors.ink.withOpacity(0.40)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    _label('Duration'),
                    const SizedBox(height: 8),
                    _Pills<int>(
                      values: _durations,
                      labels: _durations.map((d) => '$d min').toList(),
                      selected: _duration,
                      onTap: (v) => setState(() => _duration = v),
                    ),
                    const SizedBox(height: 18),

                    _label('Vibe'),
                    const SizedBox(height: 8),
                    _Pills<String>(
                      values: _vibes,
                      labels: const ['Social', 'Competitive', 'Practice', 'Beginner'],
                      selected: _vibe,
                      onTap: (v) => setState(() => _vibe = v),
                    ),
                    const SizedBox(height: 18),

                    _label(_joined > 1 ? 'Open spots (excluding who\'s in)' : 'Open spots (excluding you)'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _StepBtn(
                          icon: Icons.remove_rounded,
                          onTap: _spots > _minSpots
                              ? () => setState(() => _spots--)
                              : null,
                        ),
                        const SizedBox(width: 18),
                        Text('$_spots', style: AppFonts.display(28, color: AppColors.ink)),
                        const SizedBox(width: 18),
                        _StepBtn(
                          icon: Icons.add_rounded,
                          onTap: _players < 4
                              ? () => setState(() => _spots++)
                              : null,
                        ),
                        const SizedBox(width: 14),
                        Text('$_players players total',
                            style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55))),
                      ],
                    ),
                    const SizedBox(height: 18),

                    _label('Total court cost (Rs)'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _totalCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'e.g. 4800',
                        hintStyle: AppFonts.body(13, color: AppColors.ink.withOpacity(0.30)),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.ball, width: 2),
                        ),
                      ),
                    ),
                    if (_pricePerHead > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.ball.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Rs $_pricePerHead per head · $_players players',
                          style: AppFonts.body(12, color: AppColors.ink, weight: FontWeight.w600),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    _label('Approval mode'),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => setState(() => _autoApprove = !_autoApprove),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _autoApprove ? 'Auto-approve' : 'Manual approval',
                                    style: AppFonts.body(13,
                                        color: AppColors.ink, weight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _autoApprove
                                        ? 'Anyone can join instantly'
                                        : 'You approve each request',
                                    style: AppFonts.body(11,
                                        color: AppColors.ink.withOpacity(0.55)),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 42,
                              height: 24,
                              decoration: BoxDecoration(
                                color: _autoApprove
                                    ? AppColors.ball
                                    : AppColors.ink.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: AnimatedAlign(
                                duration: const Duration(milliseconds: 180),
                                alignment: _autoApprove
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.all(3),
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: _autoApprove
                                        ? AppColors.ink
                                        : Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    SizedBox(
                      width: double.infinity,
                      child: GestureDetector(
                        onTap: _saving ? null : _save,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: _saving ? AppColors.ink.withOpacity(0.50) : AppColors.ink,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Center(
                            child: Text(
                              _saving ? 'Saving…' : 'Save changes',
                              style: AppFonts.body(15, color: Colors.white, weight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: _saving ? null : _confirmCancel,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.hot.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.hot.withOpacity(0.30)),
                        ),
                        child: Center(
                          child: Text(
                            'Cancel match',
                            style: AppFonts.body(14, color: AppColors.hot, weight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmCancel() {
    Get.dialog(
      AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Cancel this match?',
            style: AppFonts.display(18, color: AppColors.ink)),
        content: Text(
          'The game will be removed from your list and joiners will see it disappear. This can\'t be undone.',
          style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.70)),
        ),
        actions: [
          TextButton(
            onPressed: goBack,
            child: Text('Keep match',
                style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.70))),
          ),
          TextButton(
            onPressed: () async {
              goBack(); // close dialog
              if (mounted) Navigator.of(context).pop(); // close edit sheet
              await whileBusy(() => AppController.to
                  .cancelHostedGame(widget.game.id)
                  // Offline it finishes by itself later, so don't wait for it.
                  .timeout(const Duration(seconds: 10), onTimeout: () {}));
              Get.offAllNamed(Routes.home);
              showMessage(
                '',
                '',
                titleText: Text('Match cancelled',
                    style: AppFonts.display(14, color: AppColors.ink)),
                messageText: Text('The game has been removed.',
                    style: AppFonts.body(12,
                        color: AppColors.ink.withOpacity(0.65))),
                backgroundColor: AppColors.ball,
                borderRadius: 14,
                margin: const EdgeInsets.all(16),
                duration: const Duration(seconds: 2),
              );
            },
            child: Text('Cancel match',
                style: AppFonts.body(13, color: AppColors.hot, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.55), letterSpacing: 0.4),
      );
}

class _Pills<T> extends StatelessWidget {
  const _Pills({
    required this.values,
    required this.labels,
    required this.selected,
    required this.onTap,
  });

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8, runSpacing: 8,
      children: List.generate(values.length, (i) {
        final active = values[i] == selected;
        return GestureDetector(
          onTap: () => onTap(values[i]),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: active ? AppColors.ball : Colors.white,
              borderRadius: BorderRadius.circular(kBorderRadiusPill),
              border: Border.all(color: active ? AppColors.ball : AppColors.line),
            ),
            child: Text(
              labels[i],
              style: AppFonts.body(
                12,
                color: AppColors.ink,
                weight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({required this.icon, required this.onTap});
  final IconData icon;

  /// Null when there is nothing left to add or take away.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: icon == Icons.add || icon == Icons.add_rounded ? 'More' : 'Fewer',
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.line),
        ),
        child: Icon(icon,
            color: AppColors.ink.withOpacity(onTap == null ? 0.25 : 1), size: 20),
      ),
    ));
  }
}

class _SheetText extends StatelessWidget {
  const _SheetText({required this.controller, required this.hint});
  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textCapitalization: TextCapitalization.words,
      inputFormatters: const [ProperCaseFormatter()],
      style: AppFonts.body(14, color: AppColors.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppFonts.body(14, color: AppColors.ink.withOpacity(0.30)),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.ball, width: 2),
        ),
      ),
    );
  }
}

class _SheetDropdown<T> extends StatelessWidget {
  const _SheetDropdown({
    required this.value,
    required this.items,
    required this.label,
    required this.onChanged,
    this.hint,
  });

  final T? value;
  final List<T> items;
  final String Function(T) label;
  final ValueChanged<T?> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: hint != null
              ? Text(hint!, style: AppFonts.body(14, color: AppColors.ink.withOpacity(0.30)))
              : null,
          style: AppFonts.body(14, color: AppColors.ink),
          iconEnabledColor: AppColors.ink.withOpacity(0.45),
          isExpanded: true,
          items: items
              .map((item) => DropdownMenuItem<T>(
                    value: item,
                    child: Text(label(item), style: AppFonts.body(14, color: AppColors.ink)),
                  ))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

String _fmt(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}
