import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

Game _game(String club, Duration fromNow) => Game.fromMap({
      'id': club, 'club': club, 'area': 'PECHS', 'court': 'Court 1 · Outdoor',
      'when': 'Tomorrow', 'time': '8:00 PM', 'duration': '60 min',
      'spots': 1, 'total': 4, 'hostId': 'p0', 'hostUid': 'p0',
      'startsAt': DateTime.now().add(fromNow).millisecondsSinceEpoch,
    });

void main() {
  testWidgets('upcoming matches run from the earliest to the latest', (tester) async {
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = FakeTournaments();
    addTearDown(Get.reset);
    tester.view.physicalSize = const Size(1200, 900); // all cards in view
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = Get.put(AppController(), permanent: true);
    await tester.pump(const Duration(seconds: 1));
    // The hosted game has no booking, so it is added after the booked ones.
    store.hostedGames.assignAll([_game('First', const Duration(hours: 2))]);
    store.remoteGames.assignAll([
      _game('Third', const Duration(days: 3)),
      _game('Second', const Duration(days: 1)),
      _game('Played', const Duration(hours: -5)),
    ]);
    store.bookings.assignAll(const [
      Booking(gameId: 'Third', status: 'confirmed'),
      Booking(gameId: 'Second', status: 'pending'),
      Booking(gameId: 'Played', status: 'confirmed'),
    ]);

    await tester.pumpWidget(
        GetMaterialApp(home: const Scaffold(), getPages: AppPages.routes));
    Get.toNamed(Routes.home);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final strip = find
        .ancestor(of: find.text('Awaiting host'), matching: find.byType(IntrinsicHeight))
        .first;
    Finder card(String club) => find.descendant(of: strip, matching: find.text(club));
    final x = [for (final c in ['First', 'Second', 'Third']) tester.getTopLeft(card(c)).dx];
    expect(x[0], lessThan(x[1]));
    expect(x[1], lessThan(x[2]));
    expect(card('Played'), findsNothing);

    // Without a share button to fit, the cards close up around their content.
    final withShare = tester.getSize(strip).height;
    store.hostedGames.clear();
    await tester.pump();
    expect(tester.getSize(strip).height, lessThan(withShare - 20));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
