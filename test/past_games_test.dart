import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/core/widgets/game_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

Game _game(String club, Duration fromNow, {String host = 'p0'}) => Game.fromMap({
      'id': club, 'club': club, 'area': 'PECHS', 'court': 'Court 3 · Outdoor',
      'when': 'Tomorrow', 'time': '11:00 PM', 'duration': '120 min',
      'spots': 2, 'total': 4, 'hostId': host, 'hostUid': host,
      'startsAt': DateTime.now().add(fromNow).millisecondsSinceEpoch,
    });

void main() {
  for (final (name, route) in [('Browse', Routes.browse), ('Open courts', Routes.home)]) {
    testWidgets('$name leaves out games that have started', (tester) async {
      SharedPreferences.setMockInitialValues({});
      TournamentService.instance = FakeTournaments();
      addTearDown(Get.reset);
      tester.view.physicalSize = const Size(800, 3000); // all cards in view
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = Get.put(AppController(), permanent: true);
      await tester.pump(const Duration(seconds: 1));
      store.remoteGames.assignAll([
        _game('Played', const Duration(days: -3)),
        _game('Being played', const Duration(minutes: -5)),
        _game('Open', const Duration(days: 1)),
      ]);
      store.hostedGames.assignAll([
        _game('Mine, played', const Duration(days: -1), host: 'me'),
        _game('Mine, open', const Duration(days: 2), host: 'me'),
      ]);

      await tester.pumpWidget(
          GetMaterialApp(home: const Scaffold(), getPages: AppPages.routes));
      Get.toNamed(route);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }

      final shown = tester.widgetList<GameCard>(find.byType(GameCard));
      expect({for (final card in shown) card.game.club}, {'Open', 'Mine, open'});

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
