import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/core/widgets/count_badge.dart';
import 'package:padel_partner/screens/chat/chat_screen.dart';
import 'package:padel_partner/screens/inbox/inbox_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

Game _game(String id, String club) => Game(
      id: id, club: club, area: 'PECHS', when: 'Saturday',
      time: '6:30 AM', duration: '90 min', level: 'Rookie', levelKey: 'rookie',
      price: 1000, spots: 3, total: 4, hostId: 'me', playerIds: const ['me'],
      vibe: 'Social', court: 'Court 1', weather: '—', hostUid: 'host',
    );

ChatMessage _msg(int sentAt, {String from = 'ali'}) =>
    ChatMessage(from: from, text: 'Message $sentAt', t: '3:11 PM', sentAt: sentAt);

void main() {
  late FakeTournaments fake;
  late AppController store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = fake = FakeTournaments();
    store = Get.put(AppController());
    await pumpEventQueue();
  });
  tearDown(() {
    kRemotePlayers.clear();
    Get.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openInbox(WidgetTester tester) async {
    // Wide, because the test font is much wider than the app's.
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      home: const InboxScreen(),
      getPages: [GetPage(name: Routes.chat, page: () => const ChatScreen())],
    ));
    await settle(tester);
  }

  /// Opens the only unread chat, reads it, and goes back to the list.
  Future<void> readAndGoBack(WidgetTester tester, String title) async {
    expect(find.byType(CountBadge), findsOneWidget);
    await tester.tap(find.text(title));
    await settle(tester);
    expect(find.byType(ChatScreen), findsOneWidget);
    Get.back();
    await settle(tester);
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.text(title), findsOneWidget);
    expect(find.byType(CountBadge), findsNothing);
  }

  group('the number on a row goes once the chat is read:', () {
    testWidgets('a game', (tester) async {
      store.hostedGames.add(_game('g_1', 'KMC Maidan'));
      store.gameChats['g_1'] = [_msg(1)];
      await openInbox(tester);
      await readAndGoBack(tester, 'KMC Maidan');
    });

    testWidgets('a tournament', (tester) async {
      fake.addMessage(_msg(1, from: 'u_Ali Khan'));
      store.syncTournaments(await fake.watchMine().first);
      await openInbox(tester);
      await tester.tap(find.text('Tournaments'));
      await settle(tester);
      final name = store.tournaments.firstWhere((t) => t.id == 'cup').details.name;
      await readAndGoBack(tester, name);
    });

    testWidgets('a friend', (tester) async {
      registerRemotePlayer(kMe.copyWith(id: 'ali', name: 'Ali Khan'));
      store.friendChats['ali'] =
          [_msg(DateTime.now().microsecondsSinceEpoch + 1000000)];
      await openInbox(tester);
      await tester.tap(find.text('Friends'));
      await settle(tester);
      await readAndGoBack(tester, 'Ali Khan');
    });
  });

  testWidgets("a game I joined shows its name, even if it loads after its chat",
      (tester) async {
    store.gameChats['g_1'] = [_msg(1)];
    await openInbox(tester);
    expect(find.text('Game chat'), findsOneWidget);
    expect(find.text('g_1'), findsNothing);

    store.remoteGames.add(_game('g_1', 'KMC Maidan'));
    await settle(tester);
    expect(find.text('KMC Maidan'), findsOneWidget);
    expect(find.text('Game chat'), findsNothing);
  });

  testWidgets('a cancelled game with no messages is left out', (tester) async {
    store.bookings.add(const Booking(gameId: 'g_1', status: 'confirmed'));
    await openInbox(tester);
    expect(find.text('No game chats yet'), findsOneWidget);
  });

  testWidgets('the newest message comes first, then games without any',
      (tester) async {
    store.remoteGames.addAll([
      for (final id in ['old', 'empty', 'new', 'sending']) _game(id, 'Club $id'),
    ]);
    store.bookings.add(const Booking(gameId: 'empty', status: 'confirmed'));
    store.gameChats.addAll({
      'old': [_msg(1)],
      'new': [_msg(2)],
      'sending': [_msg(0, from: 'me')],
    });
    await openInbox(tester);
    List<String> order() => tester
        .widgetList<Text>(find.textContaining('Club '))
        .map((t) => t.data!)
        .toList();
    expect(order(), ['Club sending', 'Club new', 'Club old', 'Club empty']);

    store.gameChats['old'] = [_msg(1), _msg(3)];
    await settle(tester);
    expect(order(), ['Club sending', 'Club old', 'Club new', 'Club empty']);
  });
}
