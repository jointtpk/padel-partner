import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/controllers/app_controller.dart';
import '../../app/routes.dart';
import '../../core/models/game.dart';
import '../../core/models/game_time.dart';
import '../../core/services/alert_service.dart';
import '../../core/services/billing_service.dart';
import '../../core/scene/pictures.dart';
import '../../core/scene/tilt.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/ad_banner.dart';
import '../../core/widgets/avatar_widget.dart';
import '../../core/widgets/ball_widget.dart';
import '../../core/widgets/chip_widget.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/count_badge.dart';
import '../../core/widgets/share_game_sheet.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/verified_tick.dart';
import '../../core/widgets/add_photo_card.dart';
import '../../core/widgets/game_card.dart';
import '../../core/widgets/game_court.dart';
import '../../core/widgets/raised.dart';
import '../../core/widgets/pp_logo.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppController.to;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        children: [
          // ── Main scrollable content ───────────────────────────────────────
          RefreshIndicator(
            onRefresh: store.refreshAll,
            color: AppColors.ink,
            backgroundColor: AppColors.ball,
            child: CustomScrollView(
              // `always` so the gesture works even when the content is
              // shorter than the viewport (e.g. before any games load).
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(child: _HeroHeader(store: store)),
                const SliverToBoxAdapter(child: AddPhotoCard()),
                SliverToBoxAdapter(child: _UpcomingSection(store: store)),
                SliverToBoxAdapter(child: _TrialBannerSection(store: store)),
                SliverToBoxAdapter(child: _QuickActions()),
                const SliverToBoxAdapter(child: _TournamentsCard()),
                SliverToBoxAdapter(child: _FeedSection(store: store)),
                // Bottom padding so last card clears the nav
                const SliverToBoxAdapter(child: SizedBox(height: 110)),
              ],
            ),
          ),
          // ── Floating nav ──────────────────────────────────────────────────
          Positioned(
            bottom: 0, left: 0, right: 0,
            child: Obx(() => FloatingNavBar(
              active: NavTab.home,
              unreadCount: store.unreadMessages.clamp(0, 9),
            )),
          ),
        ],
      ),
    );
  }
}

// ─── Hero header ─────────────────────────────────────────────────────────────
class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, topPad + 16, 20, 28),
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.7, 0.1),
          radius: 1.1,
          colors: [Color(0xFF5C87F2), AppColors.blue800, Color(0xFF1F3277)],
          stops: [0, 0.46, 1],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(right: -34, bottom: 26, child: RacketAndBall()),
          // Content
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top bar: logo + requests badge + avatar
              Row(
                children: [
                  // Shrinks on narrow phones to leave room for the rest
                  Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withOpacity(0.08)),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.28), blurRadius: 14, offset: const Offset(0, 4))],
                    ),
                    child: const PPLogo(size: 20, dark: true),
                  )))),
                  const SizedBox(width: 8),
                  // Pending requests badge
                  Obx(() {
                    final count = store.totalPendingRequests;
                    if (count == 0) return const SizedBox.shrink();
                    return GestureDetector(
                      onTap: () => Get.toNamed(Routes.requests),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.hot,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count NEW REQ',
                          style: AppFonts.mono(11, color: Colors.white, weight: FontWeight.w700, letterSpacing: 0.05),
                        ),
                      ),
                    );
                  }),
                  const _AlertsBell(),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => Get.toNamed(Routes.profile),
                    child: Obx(() => AvatarWidget(player: store.currentUser.value, size: 40, ring: true)),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Streak badge — only when user has played some games
              Obx(() {
                final games = store.currentUser.value.games;
                if (games < 3) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.ink.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$games games played',
                      style: AppFonts.mono(10, color: Colors.white, weight: FontWeight.w700, letterSpacing: 0.10),
                    ),
                  ),
                );
              }),
              // Headline. Leaves room for the racket, so a long name gets smaller.
              Padding(
                padding: const EdgeInsets.only(right: 122),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Game on,',
                    style: AppFonts.display(38, color: Colors.white, height: 1.1, letterSpacing: -0.84),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 122),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Obx(() {
                    final user = store.currentUser.value;
                    return Row(
                      children: [
                        Text(
                          '${user.name.trim().split(' ').first}.',
                          style: AppFonts.display(38, color: AppColors.ball, height: 1.1, letterSpacing: -0.84),
                        ),
                        if (user.isPro) ...[
                          const SizedBox(width: 10),
                          const VerifiedTick(size: 24),
                        ],
                      ],
                    );
                  }),
                ),
              ),
              const SizedBox(height: 18),
              // XP bar — derived from current user's level + tier
              Obx(() {
                final user = store.currentUser.value;
                final tier = levelByKey(user.tier);
                final progress = ((user.level - tier.rangeMin) /
                        (tier.rangeMax - tier.rangeMin))
                    .clamp(0.0, 1.0);
                final remaining = (tier.rangeMax - user.level).clamp(0.0, double.infinity);
                return Row(
                  children: [
                    Expanded(child: BallBar(value: progress)),
                    const SizedBox(width: 10),
                    Text(
                      'LVL ${user.level.toStringAsFixed(1)} · ${remaining.toStringAsFixed(1)} TO GO',
                      style: AppFonts.mono(10, color: AppColors.ball, weight: FontWeight.w700, letterSpacing: 0.10),
                    ),
                  ],
                );
              }),
            ],
          ),
        ],
      ),
    );
  }
}

/// Opens the alerts, with how many are new.
class _AlertsBell extends StatelessWidget {
  const _AlertsBell();

  @override
  Widget build(BuildContext context) => Obx(() {
        final unread = AlertService.instance.unread;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            CircleIconButton(
              icon: Icons.notifications_none_rounded,
              label: unread > 0 ? 'Alerts, $unread new' : 'Alerts',
              onTap: () => Get.toNamed(Routes.alerts),
            ),
            if (unread > 0)
              Positioned(
                top: -2, right: -2,
                child: IgnorePointer(child: ExcludeSemantics(child: CountBadge(unread))),
              ),
          ],
        );
      });
}

// ─── Upcoming matches strip ───────────────────────────────────────────────────
class _UpcomingSection extends StatelessWidget {
  const _UpcomingSection({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final upcoming = _buildUpcoming(store);

      return Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'My upcoming matches',
                      style: AppFonts.display(18, color: AppColors.ink, letterSpacing: -0.36),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${upcoming.length}',
                    style: AppFonts.mono(11, color: AppColors.ink.withOpacity(0.60)),
                  ),
                ],
              ),
            ),
            if (upcoming.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.line, style: BorderStyle.solid),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'No matches booked yet.',
                        style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.60)),
                      ),
                      const SizedBox(height: 8),
                      Raised(
                        onTap: () => Get.toNamed(Routes.browse),
                        color: AppColors.ball,
                        radius: 22,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                        child: Text('Find a game', style: AppFonts.display(12, color: AppColors.ink)),
                      ),
                    ],
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                // Every card is as tall as the tallest one needs to be
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, item) in upcoming.indexed) ...[
                        if (i > 0) const SizedBox(width: 12),
                        TiltOnScroll(child: _UpcomingCard(item: item)),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }

  List<_UpcomingItem> _buildUpcoming(AppController store) {
    // Touch the reactive lists explicitly so the enclosing Obx
    // re-runs whenever bookings or hostedGames change.
    // ignore: unused_local_variable
    final bookingsLen = store.bookings.length;
    // ignore: unused_local_variable
    final hostedLen = store.hostedGames.length;

    final items = <_UpcomingItem>[];
    for (final b in store.bookings) {
      // Resolve the game across all known sources: locally hosted (this
      // user's own games) and remote (Firestore-streamed games — needed
      // when the user is a joiner of someone else's hosted game).
      final g = store.hostedGames.firstWhereOrNull((g) => g.id == b.gameId) ??
          store.remoteGames.firstWhereOrNull((g) => g.id == b.gameId);
      if (g != null) items.add(_UpcomingItem(game: g, status: b.status));
    }
    for (final g in store.hostedGames) {
      if (!items.any((i) => i.game.id == g.id)) {
        items.add(_UpcomingItem(game: g, status: 'hosting'));
      }
    }
    final now = DateTime.now();
    return items.where((i) => !GameTime.isOver(i.game, now)).toList()
      ..sort((a, b) => GameTime.compareStarts(a.game, b.game, now));
  }
}

class _UpcomingItem {
  const _UpcomingItem({required this.game, required this.status});
  final Game game;
  final String status;
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.item});
  final _UpcomingItem item;

  @override
  Widget build(BuildContext context) {
    final g = item.game;
    final isPending  = item.status == 'pending';
    final isHosting  = item.status == 'hosting';
    final isDark     = !isPending;

    return Raised(
      onTap: () => Get.toNamed(Routes.detail, arguments: g),
      color: isPending ? Colors.white : AppColors.ink,
      radius: 22,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: SizedBox(
        width: 264,
        child: Column(
          // Cards next to a taller one spread out.
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    PPChip(
                      variant: isHosting
                          ? ChipVariant.ball
                          : (isPending ? ChipVariant.ghost : ChipVariant.defaultStyle),
                      child: Text(
                        isHosting ? 'Hosting' : (isPending ? 'Awaiting host' : 'Confirmed'),
                        style: AppFonts.body(10,
                          color: isHosting ? AppColors.ink : (isPending ? AppColors.ink : Colors.white),
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${GameTime.dayLabel(g)} · ${g.time}',
                          maxLines: 1, // else the card is measured as if it wrapped
                          style: AppFonts.mono(10,
                            color: isDark ? Colors.white.withOpacity(0.70) : AppColors.ink.withOpacity(0.70),
                            letterSpacing: 0.08,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  g.club,
                  style: AppFonts.display(20, color: isDark ? Colors.white : AppColors.ink, letterSpacing: -0.20),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${g.area} · ${g.court}',
                  style: AppFonts.body(12, color: isDark ? Colors.white.withOpacity(0.65) : AppColors.ink.withOpacity(0.65)),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${g.total - g.spots}/${g.total}',
                        style: AppFonts.display(25, color: isDark ? Colors.white : AppColors.ink),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          g.spots > 0 ? '${g.spots} OPEN' : 'FULL',
                          style: AppFonts.mono(9,
                            color: isDark ? AppColors.ball : AppColors.blue800,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      GamePhotos(game: g, edge: isDark ? AppColors.ink : Colors.white),
                    ],
                  ),
                ),
                GameCourt(game: g, size: const Size(172, 118)),
              ],
            ),
            if (isHosting && g.spots > 0) ...[
              const SizedBox(height: 4),
              Raised(
                onTap: () => showShareGameSheet(g, isHost: true),
                color: AppColors.ball,
                radius: 20,
                depth: 4,
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    'Share to fill ${g.spots} spot${g.spots > 1 ? 's' : ''}',
                    textAlign: TextAlign.center,
                    style: AppFonts.body(12, color: AppColors.ink, weight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Trial banner ─────────────────────────────────────────────────────────────
class _TrialBannerSection extends StatelessWidget {
  const _TrialBannerSection({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (store.subscription.value.plan != 'trial') return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: TrialBanner(
          daysLeft: store.subscription.value.daysLeft,
          onUpgrade: BillingService.instance.isProOnSale
              ? () => Get.toNamed(Routes.subscription)
              : null,
        ),
      );
    });
  }
}

// ─── Quick action 2-up grid ───────────────────────────────────────────────────
class _QuickActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 14),
        child: Row(
          children: [
            Expanded(
              child: _ActionTile(
                small: 'FIND',
                big: 'Join a\ngame',
                color: AppColors.ink,
                picture: const Positioned(right: -10, top: -16, child: BouncingBall()),
                onTap: () => Get.toNamed(Routes.browse),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ActionTile(
                small: 'CREATE',
                big: 'Host a\nmatch',
                color: AppColors.ball,
                picture: const Positioned(right: -14, top: -24, child: TurningRacket()),
                onTap: () => Get.toNamed(Routes.host),
              ),
            ),
          ],
        ),
      );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.small,
    required this.big,
    required this.color,
    required this.picture,
    required this.onTap,
  });
  final String small, big;
  final Color color;

  /// Sticks out over the top.
  final Widget picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = color == AppColors.ink ? Colors.white : AppColors.ink;
    return Raised(
      onTap: onTap,
      color: color,
      radius: 20,
      child: SizedBox(
        height: MediaQuery.textScalerOf(context).clamp(minScaleFactor: 1).scale(112),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            picture,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 58, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(small, style: AppFonts.mono(9, color: text.withOpacity(0.82), weight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  // Next to the picture on narrow phones
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(big, style: AppFonts.display(18, color: text, height: 1.15, letterSpacing: -0.40)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Tournaments ──────────────────────────────────────────────────────────────
class _TournamentsCard extends StatelessWidget {
  const _TournamentsCard();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Raised(
          onTap: () => Get.toNamed(Routes.tournaments),
          color: AppColors.blue800,
          radius: 20,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              const Positioned(left: 4, bottom: 2, child: TurningTrophy()),
              Padding(
                padding: const EdgeInsets.fromLTRB(88, 14, 12, 14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Tournaments', style: AppFonts.display(17, color: Colors.white)),
                      Text('Enter, organise or follow live scores',
                          style: AppFonts.body(11, color: Colors.white)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ]),
              ),
            ],
          ),
        ),
      );
}

// ─── Open courts feed ─────────────────────────────────────────────────────────
class _FeedSection extends StatelessWidget {
  const _FeedSection({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Build the feed from:
      //   1. Own hosted games that aren't already in a booking row above.
      //   2. Games discovered via Firestore (other hosts) — deduplicated
      //      against the local list and against games the user has
      //      already booked or is hosting themselves.
      // Nobody can join a game that has started, so those are left out.
      final bookedIds = store.bookings.map((b) => b.gameId).toSet();
      final hostedIds = store.hostedGames.map((g) => g.id).toSet();
      final feed = <Game>[
        ...store.hostedGames.where((g) => !bookedIds.contains(g.id)),
        ...store.remoteGames.where((g) =>
            !hostedIds.contains(g.id) && !bookedIds.contains(g.id)),
      ].where((g) => !GameTime.hasStarted(g)).toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Open courts',
                    style: AppFonts.display(22, color: AppColors.ink, letterSpacing: -0.44),
                  ),
                ),
                GestureDetector(
                  onTap: () => Get.toNamed(Routes.browse),
                  child: Text(
                    'See all →',
                    style: AppFonts.body(13, color: AppColors.blue800, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          if (feed.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      children: [
                        const BallWidget(size: 36, glow: false),
                        const SizedBox(height: 10),
                        Text(
                          'No open courts right now',
                          style: AppFonts.display(14, color: AppColors.ink, letterSpacing: -0.2),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Be the first — host a match and friends can join.',
                          textAlign: TextAlign.center,
                          style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55)),
                        ),
                        const SizedBox(height: 14),
                        Raised(
                          onTap: () => Get.toNamed(Routes.host),
                          color: AppColors.ink,
                          radius: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          child: Text(
                            'Host a match',
                            style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Court-booking promo hidden until partner integrations
                  // exist — the BOOK button has no destination yet.
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (final g in feed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TiltOnScroll(
                        key: ValueKey(g.id),
                        child: GameCard(
                          game: g,
                          onTap: () => Get.toNamed(Routes.detail, arguments: g),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    });
  }
}
