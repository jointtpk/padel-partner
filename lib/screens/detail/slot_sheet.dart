import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../app/controllers/app_controller.dart';
import '../../core/mock_data.dart';
import '../../core/models/game.dart';
import '../../core/models/game_time.dart';
import '../../core/models/player.dart';
import '../../core/navigation.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/avatar_widget.dart';
import '../../core/widgets/share_game_sheet.dart';

/// What the host can do with place [slot] on the court: invite a friend to it
/// while it is open, or move someone who is already playing there.
class SlotSheet extends StatelessWidget {
  const SlotSheet({
    super.key,
    required this.game,
    required this.slot,
    required this.playerOf,
  });

  final Game game;
  final int slot;

  /// The player behind an id in the game's line-up.
  final Player? Function(Game game, String id) playerOf;

  @override
  Widget build(BuildContext context) {
    final store = AppController.to;
    return Container(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85),
      decoration: const BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 16, 20, 20 + MediaQuery.of(context).padding.bottom),
        child: Obx(() {
          // People can join while this is open.
          final now = store.latestGame(game);
          final lineUp = store.courtLineUp(now);
          final canInvite = now.spots > 0 &&
              lineUp[slot] == null &&
              !GameTime.hasStarted(now);
          return Column(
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
              if (canInvite) ...[
                ..._heading('Invite to position ${slot + 1}',
                    "They're in as soon as they accept. If this place is taken by then, they get another open one."),
                ..._invites(store, now),
                const SizedBox(height: 14),
              ],
              ..._heading(
                  canInvite
                      ? 'Or move a player here'
                      : 'Assign player to position ${slot + 1}',
                  'Pick a confirmed player from the line-up.'),
              for (final id in now.playerIds)
                if (playerOf(now, id) case final player?)
                  _moveRow(store, now, id, player, lineUp.indexOf(id)),
            ],
          );
        }),
      ),
    );
  }

  List<Widget> _heading(String title, String text) => [
        Text(title,
            style: AppFonts.display(18, color: AppColors.ink, letterSpacing: -0.3)),
        const SizedBox(height: 4),
        Text(text,
            style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55))),
        const SizedBox(height: 16),
      ];

  List<Widget> _invites(AppController store, Game now) {
    final invited = store.invitedFriends[now.id] ?? const <String>{};
    final friends = [
      for (final f in store.friends)
        if (f.status == 'friends' && !now.playerIds.contains(f.userId))
          if (playerById(f.userId) case final player?) (uid: f.userId, player: player),
    ];
    return [
      if (friends.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Friends you add in the app show up here.',
            style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.55)),
          ),
        ),
      for (final f in friends)
        _Row(
          key: ValueKey('invite ${f.uid}'),
          leading: AvatarWidget(player: f.player, size: 40),
          title: f.player.name,
          text: invited.contains(f.uid) ? 'Invited, no answer yet' : f.player.handle,
          trailing: _InviteButton(
            invited: invited.contains(f.uid),
            onTap: () => invited.contains(f.uid)
                ? store.takeBackInvite(now.id, f.uid)
                : store.inviteFriend(now.id, f.uid, slot),
          ),
        ),
      _Row(
        leading: const CircleAvatar(
          radius: 20,
          backgroundColor: AppColors.mist,
          child: Icon(Icons.ios_share_rounded, size: 18, color: AppColors.ink),
        ),
        title: 'Invite someone else',
        text: 'Send them the link to this game',
        onTap: () {
          goBack();
          showShareGameSheet(now, isHost: true);
        },
      ),
    ];
  }

  Widget _moveRow(
      AppController store, Game now, String id, Player player, int place) {
    final isHere = place == slot;
    return _Row(
      leading: AvatarWidget(player: player, size: 40),
      title: player.name,
      text: isHere
          ? 'Currently in this position'
          : place >= 0 ? 'Currently in position ${place + 1}' : null,
      highlighted: isHere,
      trailing: isHere
          ? const Icon(Icons.check_circle_rounded, color: AppColors.ball)
          : null,
      onTap: () {
        if (!isHere) store.setCourtPosition(now, id, slot);
        goBack();
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.leading,
    required this.title,
    this.text,
    this.trailing,
    this.onTap,
    this.highlighted = false,
  });

  final Widget leading;
  final String title;
  final String? text;

  /// An arrow if left out.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: highlighted ? AppColors.ball : AppColors.line,
                width: highlighted ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: AppFonts.body(14,
                              color: AppColors.ink, weight: FontWeight.w700)),
                      if (text != null)
                        Text(text!,
                            style: AppFonts.body(11,
                                color: AppColors.ink.withOpacity(0.50))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ??
                    Icon(Icons.chevron_right_rounded,
                        color: AppColors.ink.withOpacity(0.40)),
              ],
            ),
          ),
        ),
      );
}

/// 'Invite', or 'Cancel' once invited. Greyed out while the server is asked.
class _InviteButton extends StatefulWidget {
  const _InviteButton({required this.invited, required this.onTap});
  final bool invited;
  final Future<void> Function() onTap;

  @override
  State<_InviteButton> createState() => _InviteButtonState();
}

class _InviteButtonState extends State<_InviteButton> {
  bool _busy = false;

  Future<void> _tap() async {
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    await widget.onTap();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final quiet = widget.invited || _busy;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _busy ? null : _tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: quiet ? AppColors.mist : AppColors.ink,
            borderRadius: BorderRadius.circular(kBorderRadiusPill),
          ),
          child: Text(
            _busy ? 'Wait…' : widget.invited ? 'Cancel' : 'Invite',
            style: AppFonts.body(12,
                color: quiet ? AppColors.ink : Colors.white,
                weight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
