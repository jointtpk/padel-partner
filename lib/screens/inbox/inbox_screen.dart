import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/widgets/avatar_widget.dart';
import '../../core/scene/pictures.dart';
import '../../core/scene/props.dart';
import '../../core/widgets/ball_widget.dart';
import '../../core/widgets/game_court.dart';
import '../../core/widgets/raised.dart';
import '../../core/theme/tokens.dart';
import '../../core/mock_data.dart';
import '../../core/models/booking.dart';
import '../../core/models/tournament.dart';
import '../../core/open_alert.dart';
import '../../core/services/tournament_service.dart';
import '../../core/widgets/count_badge.dart';
import '../../core/widgets/floating_nav.dart';
import '../../app/controllers/app_controller.dart';
import '../../app/routes.dart' show Routes;
import '../../core/models/game_time.dart';

// ─── Screen ───────────────────────────────────────────────────────────────────

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _tab.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppController.to;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        children: [
          Column(
            children: [
              _Header(tab: _tab),
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: [
                    _GameChatsTab(store: store),
                    _TournamentChatsTab(store: store),
                    _FriendChatsTab(store: store),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: const FloatingNavBar(active: NavTab.chat),
          ),
        ],
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.tab});
  final TabController tab;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      color: AppColors.blue900,
      padding: EdgeInsets.fromLTRB(20, top + 14, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Inbox', style: AppFonts.display(26, color: Colors.white, letterSpacing: -0.5)),
          const SizedBox(height: 14),
          TabBar(
            controller: tab,
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            indicator: const _BallIndicator(),
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: Colors.transparent,
            labelColor: AppColors.ball,
            unselectedLabelColor: Colors.white.withOpacity(0.75),
            labelStyle: AppFonts.body(14, weight: FontWeight.w600),
            unselectedLabelStyle: AppFonts.body(14),
            tabs: [
              for (final name in const ['Games', 'Tournaments', 'Friends'])
                Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name))),
            ],
          ),
        ],
      ),
    );
  }
}

/// A ball on a short line, under the open tab.
class _BallIndicator extends Decoration {
  const _BallIndicator();

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _BallIndicatorPainter();
}

class _BallIndicatorPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final tab = offset & configuration.size!;
    final at = Offset(tab.center.dx, tab.bottom - 5);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: at, width: tab.width, height: 3), const Radius.circular(2)),
        Paint()..color = AppColors.ball);
    // Rolls as it moves to another tab.
    paintBall(canvas, at, 6.5, turnY: at.dx / 6.5);
  }
}

// ─── Lists ────────────────────────────────────────────────────────────────────

/// When the last message in [chat] was sent, to put the newest chat first.
int _newest(List<ChatMessage>? chat) {
  final last = chat?.lastOrNull;
  if (last == null) return -1;
  // One still being sent has no time yet, and is newer than any other.
  return last.sentAt == 0 ? 9007199254740991 : last.sentAt;
}

class _ChatList extends StatelessWidget {
  const _ChatList({required this.count, required this.row});
  final int count;
  final Widget Function(int i) row;

  @override
  Widget build(BuildContext context) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemCount: count,
        // Rows are built after the tab's own Obx has finished, so each needs
        // one to update, for example when its chat has been read.
        itemBuilder: (_, i) => Obx(() => row(i)),
      );
}

// ─── Game chats tab ───────────────────────────────────────────────────────────

class _GameChatsTab extends StatelessWidget {
  const _GameChatsTab({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Show chats for confirmed/hosted bookings that have messages or at least exist
      final myGameIds = store.bookings
          .where((b) => b.status == 'confirmed' || b.status == 'hosting')
          .map((b) => b.gameId)
          .toList();

      // Also include any game with existing chat messages. A cancelled game
      // has neither details nor messages, so there is nothing to show.
      final allIds = {...myGameIds, ...store.gameChats.keys}
          .where((id) =>
              store.gameById(id) != null ||
              (store.gameChats[id]?.isNotEmpty ?? false))
          .toList()
        ..sort((a, b) {
          final order =
              _newest(store.gameChats[b]).compareTo(_newest(store.gameChats[a]));
          return order != 0 ? order : b.compareTo(a);
        });

      if (allIds.isEmpty) {
        return _EmptyTab(
          picture: const TurningRacket(),
          title: 'No game chats yet',
          sub: 'Join or host a game to start chatting with your team.',
        );
      }

      return _ChatList(
        count: allIds.length,
        row: (i) {
          final gameId = allIds[i];
          final game = store.gameById(gameId);
          final messages = store.gameChats[gameId] ?? [];
          final last = messages.isNotEmpty ? messages.last : null;

          return _GroupChatRow(
            picture: game == null
                ? const BallWidget(size: 30, glow: false)
                : OverflowBox(
                    maxWidth: 88, maxHeight: 70,
                    child: GameCourt(game: game, size: const Size(88, 70)),
                  ),
            title: game?.club ?? 'Game chat',
            subtitle: game == null ? null : '${game.area} · ${GameTime.dayLabel(game)}',
            lastMessage: last?.text,
            lastTime: last?.t,
            unread: store.unreadInGame(gameId),
            role: store.hostedGames.any((g) => g.id == gameId) ? 'HOST' : null,
            onTap: () => openGameChat(gameId, game?.club ?? 'Game chat'),
          );
        },
      );
    });
  }
}

// ─── Tournament chats tab ─────────────────────────────────────────────────────

class _TournamentChatsTab extends StatelessWidget {
  const _TournamentChatsTab({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) => Obx(() {
        int newest(Tournament t) =>
            _newest(store.tournamentChats[t.id]);
        // The latest message first, then the tournaments without any.
        final all = store.tournaments.toList()
          ..sort((a, b) => newest(a) == newest(b)
              ? b.details.startsOn.compareTo(a.details.startsOn)
              : newest(b).compareTo(newest(a)));
        if (all.isEmpty) {
          return const _EmptyTab(
            picture: TurningTrophy(size: Size(116, 124)),
            title: 'No tournament chats yet',
            sub: 'Enter or organise a tournament to chat with everyone in it.',
          );
        }
        return _ChatList(
          count: all.length,
          row: (i) {
            final t = all[i];
            final last = store.tournamentChats[t.id]?.lastOrNull;
            return _GroupChatRow(
              picture: const TurningTrophy(size: Size(52, 56)),
              title: t.details.name,
              subtitle: '${t.details.club} · ${t.details.dates}',
              lastMessage: last == null ? null : last.from == 'me' ? 'You: ${last.text}' : last.text,
              lastTime: last?.t,
              unread: store.unreadInTournament(t.id),
              role: t.organiserUid == TournamentService.instance.myUid ? 'HOST' : null,
              onTap: () => openTournamentChat(t.id, t.details.name),
            );
          },
        );
      });
}

class _GroupChatRow extends StatelessWidget {
  const _GroupChatRow({
    required this.picture,
    required this.title,
    required this.subtitle,
    required this.lastMessage,
    required this.lastTime,
    required this.role,
    required this.unread,
    required this.onTap,
  });

  final Widget picture;
  final String title;
  final String? subtitle;
  final String? lastMessage;
  final String? lastTime;

  /// Mine, if it is worth a label.
  final String? role;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Raised(
      onTap: onTap,
      radius: 18,
      depth: 4,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          SizedBox(width: 62, height: 58, child: Center(child: picture)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppFonts.body(14, color: AppColors.ink, weight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (lastTime != null)
                      Text(lastTime!, style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.35))),
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.40), letterSpacing: 0.2),
                  ),
                ],
                if (lastMessage != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    lastMessage!,
                    style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (unread > 0) ...[
            const SizedBox(width: 8),
            CountBadge(unread),
          ],
          if (role != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.ball.withOpacity(0.20),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(role!, style: AppFonts.mono(8, color: AppColors.ink, letterSpacing: 0.5)),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Friend chats tab ─────────────────────────────────────────────────────────

class _FriendChatsTab extends StatelessWidget {
  const _FriendChatsTab({required this.store});
  final AppController store;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final chatFriendIds = store.friendChats.keys.toList()
        ..sort((a, b) => _newest(store.friendChats[b])
            .compareTo(_newest(store.friendChats[a])));

      if (chatFriendIds.isEmpty) {
        return _EmptyTab(
          picture: const BouncingBall(),
          title: 'No messages yet',
          sub: 'Add friends from a game and start chatting.',
        );
      }

      return _ChatList(
        count: chatFriendIds.length,
        row: (i) {
          final uid = chatFriendIds[i];
          final player = playerById(uid);
          final messages = store.friendChats[uid] ?? [];
          final last = messages.isNotEmpty ? messages.last : null;
          final isMe = last?.from == 'me';

          return _FriendChatRow(
            uid: uid,
            playerName: player?.name ?? 'Unknown',
            handle: player?.handle ?? '',
            avatarColor: player?.avatarColor ?? AppColors.mist,
            initials: player?.initials ?? '??',
            lastMessage: last != null ? (isMe ? 'You: ${last.text}' : last.text) : null,
            lastTime: last?.t,
            unread: store.unreadFromFriend(uid),
          );
        },
      );
    });
  }
}

class _FriendChatRow extends StatelessWidget {
  const _FriendChatRow({
    required this.uid,
    required this.playerName,
    required this.handle,
    required this.avatarColor,
    required this.initials,
    required this.lastMessage,
    required this.lastTime,
    required this.unread,
  });

  final String uid;
  final String playerName;
  final String handle;
  final Color avatarColor;
  final String initials;
  final String? lastMessage;
  final String? lastTime;
  final int unread;

  @override
  Widget build(BuildContext context) {
    return Raised(
      onTap: () => Get.toNamed(
        Routes.chat,
        arguments: {'userId': uid, 'title': playerName, 'type': 'friend'},
      ),
      radius: 18,
      depth: 4,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          // Avatar
          AvatarWidget.of(uid: uid, initials: initials, color: avatarColor, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        playerName,
                        style: AppFonts.body(14, color: AppColors.ink, weight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (lastTime != null)
                      Text(lastTime!, style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.35))),
                  ],
                ),
                const SizedBox(height: 2),
                Text(handle, style: AppFonts.body(11, color: AppColors.ink.withOpacity(0.40))),
                if (lastMessage != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    lastMessage!,
                    style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (unread > 0) ...[
            const SizedBox(width: 8),
            CountBadge(unread),
          ],
        ],
      ),
    );
  }
}

// ─── Empty tab ────────────────────────────────────────────────────────────────

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({required this.picture, required this.title, required this.sub});
  final Widget picture;
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            picture,
            const SizedBox(height: 16),
            Text(title, style: AppFonts.display(18, color: AppColors.ink, letterSpacing: -0.3)),
            const SizedBox(height: 8),
            Text(sub, style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.50), height: 1.5), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
