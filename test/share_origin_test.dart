import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/core/widgets/share_game_sheet.dart';
import 'package:padel_partner/core/widgets/share_origin.dart';
import 'package:padel_partner/screens/tournaments/tournament_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

const _screen = Rect.fromLTWH(0, 0, 390, 844);

void main() {
  final shared = <Rect>[];

  setUp(() {
    shared.clear();
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = FakeTournaments();
    // Refuses what iPhones from iOS 26 refuse.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (call) async {
      final a = call.arguments as Map;
      double at(String key) => (a[key] as num? ?? 0).toDouble();
      final origin = Rect.fromLTWH(at('originX'), at('originY'), at('originWidth'), at('originHeight'));
      if (origin.isEmpty || _screen.intersect(origin) != origin) {
        throw PlatformException(code: 'error', message: 'sharePositionOrigin: $origin');
      }
      shared.add(origin);
      return 'done';
    });
  });
  tearDown(Get.reset);

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = _screen.size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  testWidgets('a tournament, from its header and from Invite', (tester) async {
    Get.put(AppController());
    await show(tester, const TournamentScreen(id: 'signup'));
    await tester.tap(find.bySemanticsLabel('Share tournament'));
    await tester.pumpAndSettle();
    expect(shared.single.size, const Size(44, 44));

    await tester.scrollUntilVisible(find.text('Invite'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Invite'));
    // Not pumpAndSettle: the button behind the sheet stays busy.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Share the link'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(shared, hasLength(2));
    expect(find.textContaining("Couldn't open sharing"), findsNothing);
  });

  testWidgets('a game', (tester) async {
    await show(tester, const Scaffold());
    showShareGameSheet(
      Game(
        id: 'g_1', club: 'KMC', area: 'PECHS', when: 'Tomorrow', time: '11:00 PM',
        duration: '60 min', level: 'Rookie', levelKey: 'rookie', price: 1875,
        spots: 3, total: 4, hostId: 'me', playerIds: const ['me'],
        vibe: 'Social', court: 'Maidan', weather: '',
      ),
      isHost: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(shared, hasLength(1));
  });

  testWidgets('something partly or fully off the screen', (tester) async {
    for (final (top, height) in [(-20.0, 100.0), (800.0, 100.0), (2000.0, 50.0), (0.0, 0.0), (0.0, 844.0)]) {
      final key = GlobalKey();
      await show(tester, Stack(children: [
        Positioned(top: top, left: 0, width: 390, height: height, child: SizedBox(key: key)),
      ]));
      final origin = shareOrigin(key.currentContext!);
      expect(origin.isEmpty, isFalse, reason: '$top');
      expect(_screen.intersect(origin), origin, reason: '$top');
    }
  });
}
