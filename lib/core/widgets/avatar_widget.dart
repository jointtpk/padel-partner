import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/player.dart';
import '../services/photo_service.dart';
import '../services/safety_service.dart';
import '../theme/tokens.dart';

/// A player's profile photo, or their initials if they have none.
class AvatarWidget extends StatelessWidget {
  AvatarWidget({
    super.key,
    required Player player,
    this.size = 36,
    this.ring = false,
  })  : uid = player.id,
        initials = player.initials,
        color = player.avatarColor;

  /// For someone whose whole profile isn't known.
  const AvatarWidget.of({
    super.key,
    required this.uid,
    required this.initials,
    required this.color,
    this.size = 36,
    this.ring = false,
  });

  /// `'me'` for the signed-in player.
  final String? uid;
  final String initials;
  final Color color;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: ring ? Border.all(color: AppColors.ball, width: 2) : null,
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: ClipOval(
        child: Obx(() {
          final blocked = SafetyService.instance.isBlocked(uid);
          final photos = PhotoService.instance;
          final id = uid == 'me' ? photos.myUid : uid;
          final jpeg = blocked || id == null || id.isEmpty ? null : photos.photoOf(id);
          return jpeg == null
              ? _initials()
              : Image.memory(
                  jpeg,
                  fit: BoxFit.cover,
                  // Whatever its real size, it takes little memory.
                  cacheWidth: 320,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => _initials(),
                );
        }),
      ),
    );
  }

  Widget _initials() => Center(
        child: Text(
          initials,
          // They have to stay inside the circle.
          textScaler: TextScaler.noScaling,
          style: AppFonts.display(
            size * 0.38,
            color: AppColors.ink,
            letterSpacing: size * -0.007,
          ),
        ),
      );
}

class EmptySlotWidget extends StatelessWidget {
  const EmptySlotWidget({super.key, this.size = 36, this.tappable = true, this.outlined = true});

  final double size;

  /// Whether to show a plus, which invites a tap.
  final bool tappable;

  /// Whether to draw the circle around it.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: outlined
          ? BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.ball.withOpacity(0.12),
              border: Border.all(color: AppColors.ball, width: 2, style: BorderStyle.solid),
            )
          : null,
      child: Center(
        child: tappable
            ? Text(
                '+',
                style: TextStyle(
                  color: AppColors.ball,
                  fontSize: size * 0.5,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Icon(Icons.person_outline_rounded,
                color: AppColors.ball, size: size * 0.5),
      ),
    );
  }
}
