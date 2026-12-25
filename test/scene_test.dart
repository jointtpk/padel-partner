import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/player.dart';
import 'package:padel_partner/core/scene/camera.dart';
import 'package:padel_partner/core/scene/figure.dart';
import 'package:padel_partner/core/scene/moving.dart';
import 'package:padel_partner/core/scene/pictures.dart';
import 'package:padel_partner/core/scene/rally.dart';
import 'package:padel_partner/core/scene/tilt.dart';
import 'package:padel_partner/core/widgets/avatar_widget.dart';
import 'package:padel_partner/core/widgets/court_diagram.dart';
import 'package:padel_partner/core/widgets/raised.dart';

final _players = {
  for (final (slot, name) in ['Ali Khan', 'Sana Mir', 'Omar Shah'].indexed)
    slot: kMe.copyWith(id: 'p$slot', name: name),
};

/// [scenesMove] is off in the other tests, see `flutter_test_config.dart`.
void main() {
  setUp(() => scenesMove = true);
  tearDown(() {
    scenesMove = false;
    Get.reset();
  });

  Future<void> show(WidgetTester tester, Widget child, {bool still = false}) =>
      tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(800, 600), disableAnimations: still),
          child: Scaffold(body: Align(alignment: Alignment.topLeft, child: child)),
        ),
      ));

  Future<void> run(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 30; i++) {
      await tester.pump(const Duration(milliseconds: 33));
    }
  }

  Widget court({Map<int, Player>? players, bool fromTop = false, ValueChanged<int>? onTap, ValueChanged<int>? onSide}) =>
      SizedBox(
        width: 390,
        child: CourtDiagram(
          slotAssignments: players ?? _players,
          fromTop: fromTop,
          onClaimSlot: onTap,
          onSide: onSide,
        ),
      );

  Offset marker(WidgetTester tester, String label) =>
      tester.getCenter(find.bySemanticsLabel(label));

  test('the court is seen from the near side, in the box it was given', () {
    const box = Rect.fromLTWH(10, 20, 300, 260);
    for (final yaw in [-1.35, -0.5, 0.0, 1.35]) {
      final camera = CourtCamera(yaw: yaw, pitch: .72, box: box);
      for (final x in [-6.0, 6.0]) {
        for (final z in [-11.0, 11.0]) {
          expect(box.inflate(.1).contains(camera.at(x, 0, z)), isTrue);
        }
      }
      expect(camera.at(0, 0, 10).dy, greaterThan(camera.at(0, 0, -10).dy));
      expect(camera.at(0, 3, 0).dy, lessThan(camera.at(0, 0, 0).dy));
    }
  });

  test('the ball only goes between players on both sides of the net', () {
    final rally = Rally()..players = [0, 2]; // both on the far side
    rally.step(.03);
    expect(rally.ball, isNull);

    rally.players = [0, 1, 2, 3];
    var crossed = 0;
    var before = 0.0;
    for (var i = 0; i < 1000; i++) {
      rally.step(.03);
      final (x, y, z) = rally.ball!;
      expect(x.abs(), lessThanOrEqualTo(5));
      expect(z.abs(), lessThanOrEqualTo(10));
      expect(y, greaterThan(0));
      if (before * z < 0) {
        crossed++;
        expect(y, greaterThan(.92), reason: 'over the net');
      }
      before = z;
    }
    expect(crossed, greaterThan(15));

    rally.players = [0]; // the others left
    rally.step(.03);
    expect(rally.ball, isNull);
  });

  testWidgets('tapping a player, their photo or an open place says which', (tester) async {
    final semantics = tester.ensureSemantics();
    final tapped = <int>[];
    await show(tester, court(onTap: tapped.add));
    await run(tester, 3);
    for (final (i, label) in ['Ali Khan, far left', 'Sana Mir, near left', 'Omar Shah, far right', 'Open place, near right'].indexed) {
      await tester.tapAt(marker(tester, label));
      expect(tapped.last, i);
    }
    await tester.tap(find.byType(AvatarWidget).first);
    expect(tapped.last, 0);
    semantics.dispose();
  });

  test('a player stands on the court, and drops onto it from above', () {
    final camera = CourtCamera(yaw: .5, pitch: .7, box: const Rect.fromLTWH(0, 0, 360, 300));
    Figure at(double y) => Figure(camera,
        x: 2.6, z: 5.4, height: 3, pose: (y: y, swing: 0, cheer: 0, sway: 0));
    final feet = camera.at(2.6, 0, 5.4);
    expect(at(0).area.contains(feet), isTrue);
    expect(at(0).area.center.dy, lessThan(feet.dy));
    expect(at(5).area.bottom, lessThan(at(0).area.bottom));
  });

  test('a hull goes around all the points and drops the ones inside', () {
    final hull = hullOf(const [
      Offset(0, 0), Offset(10, 0), Offset(5, 5), Offset(10, 10), Offset(0, 10),
    ]);
    expect(hull.getBounds(), const Rect.fromLTWH(0, 0, 10, 10));
    expect(hull.contains(const Offset(9, 5)), isTrue);
  });

  testWidgets('the court turns with a finger, and lies flat from above', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, court());
    await run(tester, 3);
    Offset ali() => marker(tester, 'Ali Khan, far left');
    Offset omar() => marker(tester, 'Omar Shah, far right');
    expect(omar().dy, greaterThan(ali().dy + 5));
    await tester.drag(find.byType(CourtDiagram), const Offset(140, 0));
    await run(tester, 2);
    expect(omar().dy, lessThan(ali().dy - 5));

    await show(tester, court(fromTop: true));
    await run(tester, 2);
    expect(omar().dy, moreOrLessEquals(ali().dy, epsilon: 1));
    semantics.dispose();
  });

  testWidgets('a tap on the court picks the side of the net', (tester) async {
    final sides = <int>[];
    await show(tester, court(onSide: sides.add));
    await run(tester, 3);
    final area = tester.getRect(find.byType(CourtDiagram));
    await tester.tapAt(Offset(area.center.dx, area.bottom - 60));
    await tester.tapAt(Offset(area.right - 60, area.top + 150));
    expect(sides, [1, 0]);
  });

  testWidgets('nothing moves by itself when the phone reduces motion', (tester) async {
    await show(
      tester,
      still: true,
      SingleChildScrollView(
        child: Column(children: [
          court(),
          MiniCourt(players: _players),
          const RacketAndBall(),
          const TurningTrophy(),
          const TiltOnScroll(child: BallBar(value: .5)),
        ]),
      ),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a picture stops while it is out of sight', (tester) async {
    var drawn = 0;
    await show(tester, SizedBox(
      height: 600,
      child: ListView(children: [
        MovingPicture(size: const Size(50, 50), paint: (_, __, ___) => drawn++),
        const SizedBox(height: 3000),
      ]),
    ));
    await run(tester, 1);
    expect(drawn, greaterThan(20));
    // Just above the top, where the list still keeps it.
    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await run(tester, 1);
    drawn = 0;
    await run(tester, 1);
    expect(drawn, 0);
  });

  testWidgets('a raised button goes down, and only then does its work', (tester) async {
    var pressed = 0;
    await show(tester, Raised(
      onTap: () => pressed++,
      child: const SizedBox(width: 80, height: 50, child: Text('Go')),
    ));
    final up = tester.getTopLeft(find.text('Go')).dy;
    final finger = await tester.startGesture(tester.getCenter(find.text('Go')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(find.text('Go')).dy, greaterThan(up));
    expect(pressed, 0);
    await finger.up();
    expect(pressed, 1);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Go')).dy, up);
  });
}
