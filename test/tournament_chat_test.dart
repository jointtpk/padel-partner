import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/tournament.dart';
import 'package:padel_partner/core/open_alert.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/screens/chat/chat_screen.dart';
import 'package:padel_partner/screens/inbox/inbox_screen.dart';
import 'package:padel_partner/screens/tournaments/tournament_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

const _ali = 'u_Ali Khan'; // plays in 'cup' and 'signup'

ChatMessage _message(String text, {String from = _ali, int? at}) => ChatMessage(
    from: from, text: text, t: '7:00 PM', sentAt: at ?? DateTime.now().microsecondsSinceEpoch);

void main() {
  late FakeTournaments fake;
  late AppController store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = fake = FakeTournaments();
    store = Get.put(AppController());
  });
  tearDown(Get.reset);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(home: screen, getPages: [
      GetPage(name: Routes.chat, page: () => const ChatScreen()),
    ]));
    await settle(tester);
  }

  Future<void> sync(WidgetTester tester) async {
    store.syncTournaments(await fake.watchMine().first);
    await settle(tester);
  }

  Finder chatButton() => find.bySemanticsLabel(RegExp('Tournament chat'));

  testWidgets('the organiser reads and answers a player', (tester) async {
    fake.addMessage(_message('Which court?', at: 1));
    await sync(tester);
    expect(store.unreadMessages, 1);

    await show(tester, const TournamentScreen(id: 'cup'));
    expect(find.bySemanticsLabel('Tournament chat, 1 new'), findsOneWidget);
    await tester.tap(chatButton());
    await settle(tester);
    expect(find.text('Which court?'), findsOneWidget);
    expect(find.text('Ali'), findsOneWidget);
    expect(store.unreadMessages, 0);

    await tester.enterText(find.byType(TextField), 'Court 2');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await settle(tester);
    expect(fake.chat.last.text, 'Court 2');
    expect(find.text('Court 2'), findsOneWidget);
  });

  testWidgets('a message that is refused says so', (tester) async {
    await sync(tester);
    await show(tester, const Scaffold());
    openTournamentChat('cup', 'Winter Cup');
    await settle(tester);
    expect(find.text('Tournament chat is open'), findsOneWidget);
    fake.chatFails = true;
    await store.sendTournamentMessage('cup', 'hi');
    await settle(tester);
    expect(find.textContaining("Couldn't send"), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // the message goes away
    await tester.pumpAndSettle();
  });

  testWidgets('people who only follow it have no chat', (tester) async {
    fake.uid = 'someone';
    fake.addMessage(_message('secret'));
    await sync(tester);
    expect(store.tournaments, isEmpty);
    expect(store.tournamentChats, isEmpty);
    await show(tester, const TournamentScreen(id: 'cup'));
    expect(chatButton(), findsNothing);
  });

  testWidgets('the inbox lists them, and opens them', (tester) async {
    fake.addMessage(_message('Which court?'));
    await sync(tester);
    await show(tester, const InboxScreen());
    await tester.tap(find.text('Tournaments'));
    await settle(tester);
    expect(find.text('HOST'), findsNWidgets(3)); // both rows, and the button below
    expect(find.text('Which court?'), findsOneWidget);
    await tester.tap(find.text('Winter Cup'));
    await settle(tester);
    expect(store.openChat, 'cup');
    expect(tester.takeException(), null);
  });

  testWidgets('a new message shows a banner, which opens the chat', (tester) async {
    await sync(tester);
    await show(tester, const Scaffold());
    fake.addMessage(_message('Running late'));
    await settle(tester);
    await settle(tester); // the banner slides in
    expect(find.text('Winter Cup'), findsOneWidget);
    await tester.tap(find.text('Ali Khan: Running late'));
    await settle(tester);
    expect(store.openChat, 'cup');
    await tester.pump(const Duration(seconds: 5)); // the message goes away
    await tester.pumpAndSettle();
  });

  testWidgets('a tapped notification opens the chat', (tester) async {
    await show(tester, const Scaffold());
    openPush({'kind': 'tournamentMessage', 'tournamentId': 'cup', 'title': 'Winter Cup', 'fromUid': _ali});
    await settle(tester);
    expect(store.openChat, 'cup');
  });

  testWidgets('leaving a team ends the chat; older tournaments let players in first', (tester) async {
    fake.uid = _ali;
    final mine = await fake.watchMine().first; // without playerUids
    store.syncTournaments(mine);
    store.syncTournaments(mine);
    expect(fake.calls.map((c) => c.$1), ['openChat', 'openChat'], reason: 'once for each');
    await settle(tester);
    expect(store.tournamentChats, isEmpty);

    final cup = mine.firstWhere((t) => t.id == 'cup');
    store.syncTournaments([
      Tournament(
        id: cup.id, details: cup.details, status: cup.status, organiserUid: cup.organiserUid,
        organiser: cup.organiser, memberUids: cup.memberUids, teams: cup.teams,
        standings: cup.standings, registrationEndsAt: cup.registrationEndsAt, playerUids: const [_ali],
      ),
    ]);
    await settle(tester);
    expect(store.tournamentChats.keys, ['cup']);
    store.syncTournaments(const []);
    expect(store.tournamentChats, isEmpty);
  });
}
