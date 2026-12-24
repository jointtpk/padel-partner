import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/widgets/floating_nav.dart';
import 'package:padel_partner/screens/chat/chat_screen.dart';
import 'package:padel_partner/screens/home/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChatMessage _msg(int sentAt, {String from = 'ali'}) =>
    ChatMessage(from: from, text: 'Message $sentAt', t: '3:11 PM', sentAt: sentAt);

void main() {
  late AppController store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = Get.put(AppController());
  });
  tearDown(Get.reset);

  Future<void> openHome(WidgetTester tester) async {
    // Wide, because the test font is much wider than the app's.
    tester.view.physicalSize = const Size(2400, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      home: const HomeScreen(),
      getPages: [GetPage(name: '/chat', page: () => const ChatScreen())],
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  int badge(WidgetTester tester) => tester
      .widget<FloatingNavBar>(find.byType(FloatingNavBar, skipOffstage: false))
      .unreadCount;

  // The inbox names the type of chat, and a game's page doesn't.
  for (final (from, args) in [
    ('the inbox', {'gameId': 'g_1', 'title': 'Padel', 'type': 'game'}),
    ("a game's page", {'gameId': 'g_1', 'title': 'Padel'}),
  ]) {
    testWidgets('clears when the chat is opened from $from', (tester) async {
      store.gameChats['g_1'] = [_msg(1), _msg(2, from: 'me')];
      await openHome(tester);
      expect(badge(tester), 1);

      Get.toNamed('/chat', arguments: args);
      await settle(tester);
      expect(find.text('Message 1'), findsOneWidget);

      // Seen as it arrives, because the chat is open.
      store.gameChats['g_1'] = [_msg(1), _msg(2, from: 'me'), _msg(3)];
      await settle(tester);

      Get.back();
      await settle(tester);
      expect(badge(tester), 0);

      store.gameChats['g_1'] = [_msg(1), _msg(2, from: 'me'), _msg(3), _msg(4)];
      await settle(tester);
      expect(badge(tester), 1);
    });
  }

  testWidgets('clears when messages load after the chat is opened', (tester) async {
    await openHome(tester);
    Get.toNamed('/chat', arguments: {'gameId': 'g_1', 'title': 'Padel'});
    await settle(tester);
    store.gameChats['g_1'] = [_msg(1)];
    await settle(tester);
    Get.back();
    await settle(tester);
    expect(badge(tester), 0);
  });

  test('reading one chat leaves the others unread', () {
    store.gameChats.addAll({'g_1': [_msg(1)], 'g_2': [_msg(1), _msg(2)]});
    store.markGameChatRead('g_1');
    expect(store.unreadGameMessages, 2);
  });

  test('waiting join requests are not counted', () {
    store.requests['g_1'] = [
      const JoinRequest(userId: 'ali', when: 'now'),
    ];
    expect(store.unreadGameMessages, 0);
  });

  test('stays clear after the app restarts', () async {
    store.gameChats['g_1'] = [_msg(1)];
    store.markGameChatRead('g_1');
    await pumpEventQueue();

    Get.reset();
    final restarted = Get.put(AppController());
    await pumpEventQueue();
    restarted.gameChats['g_1'] = [_msg(1)];
    expect(restarted.unreadGameMessages, 0);
    restarted.gameChats['g_1'] = [_msg(1), _msg(2)];
    expect(restarted.unreadGameMessages, 1);
  });
}
