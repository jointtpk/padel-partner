import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/screens/chat/chat_screen.dart';
import 'package:padel_partner/screens/inbox/inbox_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

void main() {
  late AppController store;
  late FakeTournaments fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = fake = FakeTournaments();
    store = Get.put(AppController(), permanent: true);
  });
  tearDown(Get.reset);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> open(WidgetTester tester, Map<String, String> chat,
      {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(home: const Scaffold(), getPages: [
      GetPage(name: Routes.chat, page: () => const ChatScreen()),
    ]));
    Get.toNamed(Routes.chat, arguments: chat);
    await settle(tester);
  }

  const game = {'gameId': 'g1', 'title': 'Padel Club'};
  final box = find.byType(TextField);
  final picker = find.byType(EmojiPicker);
  String text(WidgetTester tester) => tester.widget<TextField>(box).controller!.text;

  Future<void> openEmojis(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Emojis'));
    await settle(tester);
  }

  Future<void> pick(WidgetTester tester, String emoji) async {
    await tester.tap(find.descendant(of: picker, matching: find.text(emoji)).first);
    await settle(tester);
  }

  testWidgets('an emoji goes in at the cursor, and is sent', (tester) async {
    await open(tester, game);
    await tester.enterText(box, 'See you');
    tester.widget<TextField>(box).controller!.selection =
        const TextSelection.collapsed(offset: 3);
    await openEmojis(tester);
    await pick(tester, '😀');
    await pick(tester, '😃');
    expect(text(tester), 'See😀😃 you');

    await tester.tap(find.byIcon(Icons.backspace));
    await settle(tester);
    expect(text(tester), 'See😀 you');

    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await settle(tester);
    expect(store.gameChats['g1']!.last.text, 'See😀 you');
    expect(picker, findsOneWidget, reason: 'still open for the next message');
  });

  testWidgets('emojis and the keyboard take turns', (tester) async {
    await open(tester, game);
    await tester.showKeyboard(box);
    await openEmojis(tester);
    expect(tester.testTextInput.isVisible, false);
    await tester.tap(find.byTooltip('Keyboard'));
    await settle(tester);
    expect(picker, findsNothing);
    expect(tester.testTextInput.isVisible, true);

    await openEmojis(tester);
    await tester.tap(box);
    await settle(tester);
    expect(picker, findsNothing);
  });

  testWidgets("Android's back button closes the emojis, then the chat", (tester) async {
    await open(tester, game);
    await openEmojis(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(picker, findsNothing);
    expect(find.byType(ChatScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(ChatScreen), findsNothing);
  });

  testWidgets('the back arrow leaves the chat with the emojis open', (tester) async {
    await open(tester, game);
    await openEmojis(tester);
    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester);
    expect(find.byType(ChatScreen), findsNothing);
  });

  testWidgets('searching works above the keyboard', (tester) async {
    await open(tester, game, size: const Size(320, 568));
    await openEmojis(tester);
    await tester.tap(find.byIcon(Icons.search));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await settle(tester);
    final search = find.widgetWithText(TextField, 'Search emojis');
    expect(tester.getBottomLeft(search).dy, lessThanOrEqualTo(568 - 260));
    await tester.enterText(search, 'trophy');
    await settle(tester);
    await pick(tester, '🏆');
    expect(tester.widget<TextField>(box.first).controller!.text, '🏆');
    expect(tester.takeException(), null);
  });

  testWidgets('an emoji too many is left out', (tester) async {
    await open(tester, game);
    await tester.enterText(box, 'a' * 3999);
    await openEmojis(tester);
    await pick(tester, '😀');
    await pick(tester, '😃');
    expect(text(tester), '${'a' * 3999}😀');
  });

  testWidgets('a few emojis alone are shown large', (tester) async {
    store.gameChats['g1'] = [
      for (final t in ['🎾', '🇵🇰 👍🏽', '😀😀😀😀', '3', 'ok 👍'])
        ChatMessage(from: 'me', text: t, t: '7:00 PM'),
    ];
    await open(tester, game);
    double size(String t) => tester.widget<Text>(find.text(t)).style!.fontSize!;
    final normal = size('ok 👍');
    expect(size('🎾'), greaterThan(normal));
    expect(size('🇵🇰 👍🏽'), greaterThan(normal));
    expect(size('😀😀😀😀'), normal);
    expect(size('3'), normal);
  });

  testWidgets('tournament chats have a message box', (tester) async {
    store.friendsLoaded.value = true; // the organiser may be no friend
    await open(tester, {'type': 'tournament', 'tournamentId': 'cup', 'title': 'Winter Cup'});
    expect(box, findsOneWidget);
    expect(find.byTooltip('Emojis'), findsOneWidget);
  });

  testWidgets('from an unread tournament chat to an emoji answer, and back', (tester) async {
    store.friendsLoaded.value = true;
    fake.addMessage(ChatMessage(
        from: 'u_Ali Khan', text: 'Which court?', t: '7:00 PM',
        sentAt: DateTime.now().microsecondsSinceEpoch));
    store.syncTournaments(await fake.watchMine().first);
    await tester.pumpWidget(GetMaterialApp(home: const InboxScreen(), getPages: [
      GetPage(name: Routes.chat, page: () => const ChatScreen()),
    ]));
    await settle(tester);
    expect(store.unreadMessages, 1);
    await tester.tap(find.text('Tournaments'));
    await settle(tester);
    await tester.tap(find.text('Winter Cup'));
    await settle(tester);
    expect(store.unreadMessages, 0);
    await openEmojis(tester);
    await pick(tester, '😀');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await settle(tester);
    expect(fake.chat.last.text, '😀');
    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester);
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.textContaining('😀'), findsOneWidget, reason: 'the last message in the inbox');
    expect(store.unreadMessages, 0);
  });

  testWidgets('the emojis go away when the friendship ends', (tester) async {
    store.friends.assignAll(const [FriendEntry(userId: 'p0', status: 'friends')]);
    store.friendsLoaded.value = true;
    await open(tester, {'type': 'friend', 'userId': 'p0', 'title': 'Ali'});
    await openEmojis(tester);
    store.friends.clear();
    await settle(tester);
    expect(picker, findsNothing);
    expect(find.textContaining("aren't friends"), findsOneWidget);
  });
}
