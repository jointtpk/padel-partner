import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/models/player_alert.dart';
import '../../core/open_alert.dart';
import '../../core/services/alert_service.dart';
import '../../core/services/push_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/circle_icon_button.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  final _service = AlertService.instance;

  /// Stay marked as new until the screen is closed, although seeing them
  /// here already counts as read.
  final _new = <String>{};

  @override
  void dispose() {
    _service.markAllRead();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          Container(
            color: AppColors.blue900,
            padding: EdgeInsets.fromLTRB(20, top + 12, 20, 18),
            child: Row(
              children: [
                PageBackButton(),
                const SizedBox(width: 14),
                Expanded(
                  child: Text('Alerts',
                      style: AppFonts.display(24,
                          color: Colors.white, letterSpacing: -0.4)),
                ),
              ],
            ),
          ),
          Obx(() => PushService.instance.isAllowed.value
              ? const SizedBox.shrink()
              : const _TurnOnCard()),
          Expanded(
            child: Obx(() {
              final alerts = _service.alerts;
              if (alerts.isEmpty) return const _Empty();
              _new.addAll([for (final a in alerts) if (!a.read) a.id]);
              return ListView.separated(
                padding: EdgeInsets.fromLTRB(
                    0, 8, 0, 24 + MediaQuery.of(context).padding.bottom),
                itemCount: alerts.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: AppColors.line, indent: 78),
                itemBuilder: (_, i) => _AlertRow(
                    alert: alerts[i], isNew: _new.contains(alerts[i].id)),
              );
            }),
          ),
        ],
      ),
    );
  }
}

IconData _iconFor(PlayerAlert a) => switch (a.kind) {
      'joinRequest' || 'playerJoined' => Icons.person_add_alt_1_outlined,
      'joinApproved' => Icons.check_circle_outline_rounded,
      'gameInvite' || 'gameHosted' => Icons.sports_tennis_rounded,
      'joinDeclined' || 'inviteDeclined' || 'gameCancelled' || 'tournamentCancelled' =>
        Icons.event_busy_outlined,
      'gameChanged' || 'tournamentChanged' => Icons.edit_calendar_outlined,
      'gameReminder' || 'tournamentMatch' => Icons.schedule_rounded,
      'friendRequest' || 'friendAccepted' => Icons.group_outlined,
      _ when a.tournamentId != null => Icons.emoji_events_outlined,
      _ => Icons.notifications_none_rounded,
    };

/// 'Now', '5 min', '3 h' or '2 d' ago.
@visibleForTesting
String agoText(DateTime at, DateTime now) {
  final ago = now.difference(at);
  if (ago.inMinutes < 1) return 'Now';
  if (ago.inHours < 1) return '${ago.inMinutes} min';
  if (ago.inDays < 1) return '${ago.inHours} h';
  return '${ago.inDays} d';
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.alert, required this.isNew});
  final PlayerAlert alert;
  final bool isNew;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          onTap: () => openAlert(alert),
          child: Container(
            color: isNew ? AppColors.blue50 : null,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isNew ? AppColors.ball : AppColors.mist,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_iconFor(alert), color: AppColors.ink, size: 21),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(alert.title,
                          style: AppFonts.body(14, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(alert.body,
                          style: AppFonts.body(12,
                              color: AppColors.ink.withOpacity(0.70))),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(agoText(alert.createdAt, DateTime.now()),
                    style: AppFonts.mono(10,
                        color: AppColors.ink.withOpacity(0.60))),
              ],
            ),
          ),
        ),
      );
}

class _TurnOnCard extends StatelessWidget {
  const _TurnOnCard();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: AppColors.ballSoft,
          borderRadius: BorderRadius.circular(kBorderRadius),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Notifications are off, so you only see news while the app is open.',
                style: AppFonts.body(12),
              ),
            ),
            TextButton(
              onPressed: PushService.instance.openSettings,
              child: Text('Turn on',
                  style: AppFonts.body(13, weight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 44),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.notifications_none_rounded,
                  size: 44, color: AppColors.blue800),
              const SizedBox(height: 14),
              Text('Nothing new', style: AppFonts.display(18)),
              const SizedBox(height: 8),
              Text(
                'Join requests, friend requests, and changes to your games and tournaments show here.',
                textAlign: TextAlign.center,
                style: AppFonts.body(13,
                    color: AppColors.ink.withOpacity(0.70), height: 1.5),
              ),
            ],
          ),
        ),
      );
}
