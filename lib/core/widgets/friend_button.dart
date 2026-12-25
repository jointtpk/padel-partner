import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../app/controllers/app_controller.dart';
import '../theme/tokens.dart';
import '../messages.dart';
import 'safety_menu.dart';

/// Adds the player with [uid] as a friend, or accepts them if they asked first.
/// Then shows where things stand, and pressing it offers to undo that. With [compact] it is only
/// a small round icon, to sit on the corner of an avatar.
class FriendButton extends StatelessWidget {
  const FriendButton({
    super.key,
    required this.uid,
    required this.name,
    this.compact = false,
  });

  final String uid;
  final String name;
  final bool compact;

  @override
  Widget build(BuildContext context) => Obx(() {
        final status = AppController.to.getFriendStatus(uid);
        final (icon, text, label, back, front) = switch (status) {
          'friends' => (Icons.check_rounded, 'Friends',
              'You and $name are friends. Remove friend', AppColors.success, Colors.white),
          'pending_out' => (Icons.schedule_rounded, 'Sent',
              'Friend request to $name is waiting. Cancel request', AppColors.mist, AppColors.ink),
          'pending_in' => (Icons.person_add_alt_1_rounded, 'Accept',
              "Accept $name's friend request", AppColors.hot, Colors.white),
          _ => (Icons.person_add_alt_1_rounded, 'Add',
              'Add $name as a friend', AppColors.ink, Colors.white),
        };
        return Semantics(
          container: true, // not read out as part of the row it is in
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _tap(status),
            child: compact
                ? Align(
                    alignment: Alignment.topLeft,
                    child: Container(
                      margin: const EdgeInsets.all(3),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: back,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Icon(icon, size: 12, color: front),
                    ),
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      color: back,
                      borderRadius: BorderRadius.circular(kBorderRadiusPill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 15, color: front),
                        const SizedBox(width: 5),
                        Text(text,
                            style: AppFonts.body(11, color: front, weight: FontWeight.w600)),
                      ],
                    ),
                  ),
          ),
        );
      });

  void _tap(String status) {
    HapticFeedback.lightImpact();
    if (status == 'friends' || status == 'pending_out') {
      confirmRemoveFriend(uid: uid, name: name);
      return;
    }
    AppController.to.addFriend(uid);
    final message = status == 'none'
        ? 'Friend request sent to $name.'
        : 'You and $name are friends now.';
    showNote(
      messageText: Text(message, style: AppFonts.body(13, color: AppColors.ink)),
      backgroundColor: AppColors.ball,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 2),
    );
  }
}
