import 'package:flutter/material.dart';
import '../models/player.dart';
import '../theme/tokens.dart';
import 'avatar_widget.dart';

class CourtDiagram extends StatelessWidget {
  const CourtDiagram({
    super.key,
    this.slotAssignments = const {},
    this.slotCount = 4,
    this.onClaimSlot,
    this.badges = const {},
  });

  /// slotIndex (0..3) -> Player who has claimed it.
  final Map<int, Player> slotAssignments;

  /// Number of slots to render — typically `game.total`. The court is a
  /// 2v2 padel court with 4 corners; smaller games (e.g. 1v1 with 2
  /// players, or 2v1 with 3) leave the unused corners blank instead of
  /// drawing empty placeholder dots that the user reads as "missing
  /// players".
  final int slotCount;

  /// Tapped on a slot (filled or empty). When null, slots are not
  /// interactive. Hosts pass a handler that opens the player picker.
  final ValueChanged<int>? onClaimSlot;

  /// Slot index → what to show on the corner of the player there. Beside the
  /// middle of the avatar, so that tapping the player still moves them.
  final Map<int, Widget> badges;

  static const _positions = [
    Alignment(-0.56, -0.64), // 0: top-left
    Alignment(0.56, -0.64),  // 1: top-right
    Alignment(-0.56, 0.64),  // 2: bottom-left
    Alignment(0.56, 0.64),   // 3: bottom-right
  ];

  @override
  Widget build(BuildContext context) {
    final slots = slotCount.clamp(1, 4);
    return AspectRatio(
      aspectRatio: 2.0,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.blue200, width: 2),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.blue700, AppColors.blue800],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: LayoutBuilder(builder: (context, court) => Stack(
            children: [
              CustomPaint(painter: _CourtLinePainter(), size: Size.infinite),
              for (int i = 0; i < slots; i++)
                Align(
                  alignment: _positions[i],
                  child: _slotAt(i),
                ),
              for (final MapEntry(key: i, value: badge) in badges.entries)
                if (i < slots)
                  Positioned(
                    // The avatar is 40 wide, and its middle is where the
                    // alignment puts it.
                    left: (court.maxWidth + _positions[i].x * (court.maxWidth - 40)) / 2 + 2,
                    top: (court.maxHeight + _positions[i].y * (court.maxHeight - 40)) / 2 + 2,
                    width: 38,
                    height: 38,
                    child: badge,
                  ),
            ],
          )),
        ),
      ),
    );
  }

  Widget _slotAt(int i) {
    final p = slotAssignments[i];
    if (p != null) {
      if (onClaimSlot != null) {
        return GestureDetector(
          onTap: () => onClaimSlot!(i),
          child: AvatarWidget(player: p, size: 40, ring: true),
        );
      }
      return AvatarWidget(player: p, size: 40, ring: true);
    }
    if (onClaimSlot != null) {
      return GestureDetector(
        onTap: () => onClaimSlot!(i),
        child: const EmptySlotWidget(size: 40),
      );
    }
    return const EmptySlotWidget(size: 40, tappable: false);
  }
}

class _CourtLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.35)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final glassPaint = Paint()
      ..color = Colors.white.withOpacity(0.35)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(6, 6, size.width - 12, size.height - 12),
        const Radius.circular(10),
      ),
      glassPaint,
    );

    final netPaint = Paint()
      ..color = AppColors.ball
      ..strokeWidth = 2.0;
    canvas.drawLine(
      Offset(size.width / 2, size.height * 0.10),
      Offset(size.width / 2, size.height * 0.90),
      netPaint,
    );

    canvas.drawLine(
      Offset(size.width * 0.15, size.height / 2),
      Offset(size.width * 0.85, size.height / 2),
      linePaint,
    );

    final textPainter = TextPainter(
      text: TextSpan(
        text: 'NET',
        style: AppFonts.mono(9,
          color: AppColors.ink,
          weight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // A pill behind the word, so the net does not run through it.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: size.center(Offset.zero),
          width: textPainter.width + 14,
          height: textPainter.height + 6,
        ),
        const Radius.circular(999),
      ),
      Paint()..color = AppColors.ball,
    );
    textPainter.paint(
      canvas,
      Offset(size.width / 2 - textPainter.width / 2, size.height / 2 - textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}
