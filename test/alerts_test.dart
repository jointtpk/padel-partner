import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/player_alert.dart';
import 'package:padel_partner/core/open_alert.dart';
import 'package:padel_partner/core/services/alert_service.dart';
import 'package:padel_partner/core/services/push_service.dart';
import 'package:padel_partner/core/services/safety_service.dart';
import 'package:padel_partner/core/widgets/floating_nav.dart';
import 'package:padel_partner/screens/alerts/alerts_screen.dart';
import 'package:padel_partner/screens/chat/chat_screen.dart';
import 'package:padel_partner/screens/friends/friends_screen.dart';
import 'package:padel_partner/screens/home/home_screen.dart';
import 'package:padel_partner/screens/inbox/inbox_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _service = AlertService.instance;

PlayerAlert _alert(String id,
        {String kind = 'joinRequest',
        bool read = false,
        String? fromUid,
        String? gameId,
        String? tournamentId,
        Duration ago = Duration.zero}) =>
    PlayerAlert(
      id: id,
      kind: kind,
      title: 'Title $id',
      body: 'Body $id',
      createdAt: DateTime.now().subtract(ago),
      read: read,
      fromUid: fromUid,
      gameId: gameId,
      tournamentId: tournamentId,
    );

ChatMessage _message(String text, {String from = 'ali', int minutesAgo = 0}) =>
    ChatMessage(
      from: from,
      text: text,
      t: '3:11 PM',
      sentAt: DateTime.now()
          .add(Duration(seconds: 1, minutes: -minutesAgo))
          .microsecondsSinceEpoch,
    );

void main() {
  late AppController store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = Get.put(AppController());
    await pumpEventQueue();
  });
  tearDown(() {
    _service.stop();
    SafetyService.instance.blocked.clear();
    PushService.instance.isAllowed.value = true;
    Get.reset();
  });

  Widget stub(String name) => Scaffold(body: Text('$name ${Get.arguments}'));

  Future<void> open(WidgetTester tester, Widget home,
      {Size size = const Size(800, 852)}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(home: home, getPages: [
      GetPage(name: Routes.chat, page: () => const ChatScreen()),
      GetPage(name: Routes.friends, page: () => const FriendsScreen()),
      GetPage(name: Routes.alerts, page: () => const AlertsScreen()),
      GetPage(name: Routes.requests, page: () => stub('requests')),
      GetPage(name: Routes.tournament, page: () => stub('tournament')),
    ]));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> bannerGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 2));
  }

  group('banner', () {
    testWidgets('shows a new alert once and opens it', (tester) async {
      await open(tester, const SizedBox());
      _service.show([_alert('old')]);
      await settle(tester);
      expect(find.text('Title old'), findsNothing);

      _service.show([_alert('new'), _alert('old')]);
      await settle(tester);
      expect(find.text('Title new'), findsOneWidget);
      await tester.tap(find.text('Title new'));
      await settle(tester);
      expect(find.text('requests null'), findsOneWidget);
      await bannerGone(tester);

      _service.show([_alert('new'), _alert('old')]);
      await settle(tester);
      expect(find.text('Title new'), findsNothing);
    });

    testWidgets('stays away for old, read and blocked alerts', (tester) async {
      await open(tester, const SizedBox());
      SafetyService.instance.blocked.add('bad');
      _service.show([]);
      _service.show([
        _alert('late', ago: const Duration(minutes: 10)),
        _alert('read', read: true),
        _alert('bad', fromUid: 'bad'),
      ]);
      await settle(tester);
      expect(Get.isSnackbarOpen, isFalse);
      expect(_service.alerts.map((a) => a.id), ['late', 'read']);
      expect(_service.unread, 1);
    });

    testWidgets('shows a new message unless its chat is open', (tester) async {
      await open(tester, const SizedBox());
      var opened = 0;
      void arrive(List<ChatMessage>? before, List<ChatMessage> now) =>
          store.showNewMessage('g_1', 'Padel Up', before, now,
              onTap: () => opened++);
      final hi = _message('hi');

      arrive(null, [hi]); // the chat has only just loaded
      arrive([hi], [hi, _message('mine', from: 'me')]);
      arrive([], [_message('from this morning', minutesAgo: 60)]);
      store.openChat = 'g_1';
      arrive([], [hi]);
      await settle(tester);
      expect(Get.isSnackbarOpen, isFalse);

      store.openChat = 'ali';
      arrive([], [hi]);
      await settle(tester);
      await tester.tap(find.text('Padel Up'));
      await bannerGone(tester);
      expect(opened, 1);
    });

    testWidgets('plays the sound once for several at a time, and never when '
        'notifications are off', (tester) async {
      const channel = MethodChannel('padel_partner/notifications');
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel, (call) async => calls.add(call.method));
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
      final push = PushService.instance..lastTone = null;
      await open(tester, const SizedBox());
      _service.show([]);

      push.isAllowed.value = false;
      _service.show([_alert('a')]);
      await bannerGone(tester);
      expect(calls, isEmpty);

      push.isAllowed.value = true;
      _service.show([_alert('b'), _alert('a')]);
      await bannerGone(tester);
      _service.show([_alert('c'), _alert('b'), _alert('a')]);
      await bannerGone(tester);
      expect(calls, ['playTone']);

      push.lastTone = DateTime.now().subtract(const Duration(seconds: 16));
      _service.show([_alert('d'), _alert('c'), _alert('b'), _alert('a')]);
      await settle(tester);
      expect(calls, ['playTone', 'playTone']);
      await bannerGone(tester);
    });
  });

  group('opening', () {
    testWidgets('goes to what it is about', (tester) async {
      await open(tester, const SizedBox());
      openAlert(_alert('t', kind: 'tournamentDraw', tournamentId: 'cup'));
      await settle(tester);
      expect(find.text('tournament cup'), findsOneWidget);

      openAlert(_alert('f', kind: 'friendRequest', fromUid: 'ali'));
      await settle(tester);
      expect(
          tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1);

      openPush({'kind': 'gameMessage', 'gameId': 'g_1', 'title': 'Padel Up'});
      await settle(tester);
      expect(store.openChat, 'g_1');
      openPush({'kind': 'directMessage', 'fromUid': 'ali', 'title': 'Ali'});
      await settle(tester);
      expect(store.openChat, 'ali');
      openPush({'kind': 'directMessage', 'fromUid': 'ali', 'title': 'Ali'});
      await settle(tester);
      Get.back(); // only one chat with Ali was opened
      await settle(tester);
      expect(find.text('Padel Up'), findsOneWidget);
    });

    testWidgets('something this version does not know shows the alerts',
        (tester) async {
      await open(tester, const SizedBox());
      openAlert(_alert('x', kind: 'fromTheFuture'));
      await settle(tester);
      expect(find.byType(AlertsScreen), findsNothing);
      openPush({'kind': 'fromTheFuture'});
      await settle(tester);
      expect(find.byType(AlertsScreen), findsOneWidget);
    });
  });

  group('the bell', () {
    for (final width in [320.0, 800.0]) {
      testWidgets('counts new alerts at $width wide', (tester) async {
        _service.show([_alert('a'), _alert('b'), _alert('c', read: true)]);
        await open(tester, const HomeScreen(), size: Size(width, 852));
        // The test font is wider than the app's, so only the bell is checked.
        while (tester.takeException() != null) {}
        final bell = find.bySemanticsLabel('Alerts, 2 new');
        expect(bell, findsOneWidget);
        expect(tester.getRect(bell).right, lessThan(width - 40));
        await tester.tap(bell);
        await settle(tester);
        while (tester.takeException() != null) {}
        expect(find.text('Title a'), findsOneWidget);
      });
    }
  });

  testWidgets('the list says when the phone blocks notifications', (tester) async {
    await open(tester, const AlertsScreen());
    expect(find.text('Nothing new'), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);
    PushService.instance.isAllowed.value = false;
    _service.show([_alert('a')]);
    await settle(tester);
    expect(find.text('Turn on'), findsOneWidget);
    expect(find.text('Title a'), findsOneWidget);
  });

  test('says how long ago', () {
    final now = DateTime(2026, 12, 24, 12);
    expect([
      for (final d in const [
        Duration(seconds: -5),
        Duration(minutes: 5),
        Duration(hours: 3),
        Duration(days: 2),
      ])
        agoText(now.subtract(d), now),
    ], ['Now', '5 min', '3 h', '2 d']);
  });

  group('direct messages', () {
    test('count as unread, except those from before this was counted', () {
      store.friendChats['ali'] = [
        _message('old', minutesAgo: 60),
        _message('new'),
        _message('mine', from: 'me'),
      ];
      expect(store.unreadMessages, 1);
      store.markFriendChatRead('ali');
      expect(store.unreadMessages, 0);
    });

    testWidgets('show in the inbox and are read by opening the chat',
        (tester) async {
      store.friendChats['ali'] = [_message('new')];
      store.gameChats['g_1'] = [_message('one'), _message('two')];
      await open(tester, const HomeScreen());
      int badge() => tester
          .widget<FloatingNavBar>(
              find.byType(FloatingNavBar, skipOffstage: false))
          .unreadCount;
      expect(badge(), 3);
      openFriendChat('ali', 'Ali');
      await settle(tester);
      Get.back();
      await settle(tester);
      expect(badge(), 2);
      expect(store.openChat, isNull);

      Get.to(() => const InboxScreen());
      await settle(tester);
      expect(find.text('2'), findsOneWidget);
    });
  });
}
