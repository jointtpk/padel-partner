import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/controllers/app_controller.dart';
import '../services/safety_service.dart';
import '../theme/tokens.dart';
import '../navigation.dart';
import '../messages.dart';

/// Report / block entry point for another user, and to remove a friend. Pass [content] when the menu
/// is opened from a specific message, so the report carries what was said.
class SafetyMenuButton extends StatelessWidget {
  const SafetyMenuButton({
    super.key,
    required this.uid,
    required this.name,
    this.color,
    this.onBlocked,
  });

  final String uid;
  final String name;
  final Color? color;
  final VoidCallback? onBlocked;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Options for $name',
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.more_vert_rounded,
            size: 20, color: color ?? AppColors.ink.withOpacity(0.45)),
        onPressed: () => showSafetyMenu(uid: uid, name: name, onBlocked: onBlocked),
      );
}

const _reasons = [
  'Harassment or abuse',
  'Inappropriate content',
  'Inappropriate photo',
  'Spam or fake profile',
  'Safety concern',
];

void showSafetyMenu({
  required String uid,
  required String name,
  String? content,
  VoidCallback? onBlocked,
}) {
  _sheet(name, [
    if (AppController.to.isFriend(uid))
      _row(Icons.person_remove_outlined, 'Remove friend', () {
        goBack();
        confirmRemoveFriend(uid: uid, name: name);
      }),
    _row(Icons.flag_outlined, content == null ? 'Report $name' : 'Report message', () {
      goBack();
      _sheet('Why are you reporting this?', [
        for (final reason in _reasons)
          _row(Icons.chevron_right_rounded, reason, () async {
            goBack();
            final ok = await AppController.to.reportUser(uid, reason, content: content);
            _toast(ok
                ? 'Report sent. Thanks for telling us.'
                : "Couldn't send the report. Check your connection and try again.");
          }),
      ]);
    }),
    _row(Icons.block_rounded, 'Block $name', () {
      goBack();
      Get.dialog(AlertDialog(
        title: Text('Block $name?'),
        content: const Text(
            "You won't see their games, messages or requests. You can unblock them from your account settings."),
        actions: [
          TextButton(onPressed: goBack, child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              goBack();
              await AppController.to.blockUser(uid);
              onBlocked?.call();
              _toast('$name is blocked.');
            },
            child: const Text('Block', style: TextStyle(color: AppColors.hot)),
          ),
        ],
      ));
    }),
  ]);
}

/// Asks before ending the friendship with [uid] or, while they haven't
/// answered yet, cancelling my request.
void confirmRemoveFriend({required String uid, required String name}) {
  final asked = AppController.to.getFriendStatus(uid) == 'pending_out';
  Get.dialog(AlertDialog(
    title: Text(asked ? 'Cancel your friend request?' : 'Remove $name as a friend?'),
    content: Text(asked
        ? '$name will no longer see it.'
        : "You won't be able to message each other. They aren't told."),
    actions: [
      TextButton(onPressed: goBack, child: Text(asked ? 'Keep it' : 'Keep')),
      TextButton(
        onPressed: () {
          goBack();
          AppController.to.removeFriend(uid);
        },
        child: Text(asked ? 'Cancel request' : 'Remove friend',
            style: const TextStyle(color: AppColors.hot)),
      ),
    ],
  ));
}

/// Lists blocked users so they can be unblocked.
void showBlockedUsers() {
  _sheet('Blocked players', [
    Obx(() {
      final blocked = SafetyService.instance.blocked.toList();
      if (blocked.isEmpty) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text("You haven't blocked anyone."),
        );
      }
      return Column(mainAxisSize: MainAxisSize.min, children: [
        for (final uid in blocked)
          ListTile(
            title: Text(SafetyService.instance.nameOf(uid)),
            trailing: TextButton(
              onPressed: () => AppController.to.unblockUser(uid),
              child: const Text('Unblock'),
            ),
          ),
      ]);
    }),
  ]);
}

Widget _row(IconData icon, String label, VoidCallback onTap) => ListTile(
      leading: Icon(icon, color: AppColors.ink),
      title: Text(label, style: AppFonts.body(15, color: AppColors.ink)),
      onTap: onTap,
    );

void _sheet(String title, List<Widget> children) => Get.bottomSheet(
      Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(title, style: AppFonts.display(18, color: AppColors.ink)),
                ),
                ...children,
              ],
            ),
          ),
        ),
      ),
      isScrollControlled: true,
    );

void _toast(String msg) => showNote(
      message: msg,
      margin: const EdgeInsets.all(16),
      borderRadius: 14,
      backgroundColor: AppColors.ink,
    );
