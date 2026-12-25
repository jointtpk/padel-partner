import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/models/player.dart';
import 'package:padel_partner/core/services/game_sync_service.dart';
import 'package:padel_partner/core/services/backend_service.dart';
import 'package:padel_partner/core/services/player_search_service.dart';
import 'package:padel_partner/core/services/safety_service.dart';
import 'package:padel_partner/core/widgets/friend_button.dart';
import 'package:padel_partner/screens/chat/chat_screen.dart';
import 'package:padel_partner/screens/friends/friends_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Player _player(String uid) => kMe.copyWith(id: uid, name: 'Name $uid');

RemoteFriendEntry _entry(String uid, String status, {bool profile = true}) =>
    RemoteFriendEntry(
        otherUid: uid, status: status, otherSnapshot: profile ? _player(uid) : null);

Game _game(String id, {String host = 'host', List<String> joined = const []}) => Game(
      id: id, club: 'Club $id', area: 'PECHS', when: 'Saturday',
      time: '6:30 AM', duration: '90 min', level: 'Rookie', levelKey: 'rookie',
      price: 1000, spots: 3, total: 4, hostId: 'me', playerIds: ['me', ...joined],
      vibe: 'Social', court: 'Court 1', weather: '—', hostUid: host,
      hostSnapshot: _player(host),
      playerSnapshots: {for (final uid in joined) uid: _player(uid)},
    );

class _FakeSearch extends PlayerSearchService {
  final asked = <String>[];
  @override
  Future<List<Player>> search(String query) async {
    asked.add(query);
    if (query == 'down') throw const BackendException('No connection.');
    return [for (final uid in ['ali', 'sara']) if (uid.startsWith(query)) _player(uid)];
  }
}

void main() {
  late AppController store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = Get.put(AppController(), permanent: true);
    await pumpEventQueue();
  });
  tearDown(() async {
    await SafetyService.instance.clear();
    kRemotePlayers.clear();
    Get.reset();
  });

  Future<void> show(WidgetTester tester, Widget home) async {
    // Wide, because the test font is much wider than the app's.
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      home: home,
      getPages: [GetPage(name: '/chat', page: () => const ChatScreen())],
    ));
    await tester.pumpAndSettle();
  }

  group('the list follows the server', () {
    test('someone who declined or removed me is gone', () {
      store.syncFriends([_entry('ali', 'pending_out'), _entry('sara', 'friends')]);
      store.syncFriends([_entry('sara', 'friends')]);
      expect(store.getFriendStatus('ali'), 'none');
      store.syncFriends([]);
      expect(store.friends, isEmpty);
    });

    test('blocked players stay hidden, and are remembered by name', () async {
      store.syncFriends([_entry('ali', 'friends')]);
      await store.blockUser('ali');
      store.syncFriends([_entry('ali', 'pending_in')]);
      expect(store.friends, isEmpty);
      await SafetyService.instance.load(); // as after a restart
      expect(SafetyService.instance.nameOf('ali'), 'Name ali');
    });

    test('the chat goes with the friendship', () {
      store.syncFriends([_entry('ali', 'friends'), _entry('sara', 'friends')]);
      const message = ChatMessage(from: 'ali', text: 'Hi', t: '3:11 PM', sentAt: 1);
      store.friendChats.addAll({'ali': [message], 'sara': [message]});
      store.syncFriends([_entry('sara', 'friends')]);
      expect(store.friendChats.keys, ['sara']);
    });
  });

  group('the friend button', () {
    for (final compact in [false, true]) {
      testWidgets('removes a friend after asking, compact: $compact', (tester) async {
        store.friends.add(const FriendEntry(userId: 'ali', status: 'friends'));
        await show(tester, Scaffold(
            body: Center(child: SizedBox(
                child: FriendButton(uid: 'ali', name: 'Ali', compact: compact)))));
        final button = find.byIcon(Icons.check_rounded);

        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keep'));
        await tester.pumpAndSettle();
        expect(store.isFriend('ali'), isTrue);

        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove friend'));
        await tester.pumpAndSettle();
        expect(store.getFriendStatus('ali'), 'none');
        expect(find.byIcon(Icons.person_add_alt_1_rounded), findsOneWidget);
      });
    }

    testWidgets('cancels a request after asking', (tester) async {
      store.friends.add(const FriendEntry(userId: 'ali', status: 'pending_out'));
      await show(tester, const Scaffold(body: FriendButton(uid: 'ali', name: 'Ali')));
      await tester.tap(find.text('Sent'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel request'));
      await tester.pumpAndSettle();
      expect(store.getFriendStatus('ali'), 'none');
    });
  });

  group('the friends page', () {
    testWidgets('removes a friend from the menu', (tester) async {
      store.syncFriends([_entry('ali', 'friends')]);
      await show(tester, const FriendsScreen());
      await tester.tap(find.byTooltip('Options for Name ali'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove friend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove friend').last);
      await tester.pumpAndSettle();
      expect(find.text('No friends yet'), findsOneWidget);
    });

    testWidgets('accepts, declines and cancels requests, also without a profile', (tester) async {
      store.syncFriends([
        _entry('ali', 'pending_in'),
        _entry('sara', 'pending_in', profile: false),
        _entry('omar', 'pending_out'),
      ]);
      await show(tester, const FriendsScreen());
      await tester.tap(find.text('Requests'));
      await tester.pumpAndSettle();
      expect(find.text('Player'), findsOneWidget);
      await tester.tap(find.text('Accept').first);
      await tester.pumpAndSettle();
      expect(store.isFriend('ali'), isTrue);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('No pending friend requests.'), findsOneWidget);
    });

    testWidgets('suggests players from my games first, then others', (tester) async {
      store.hostedGames.add(_game('mine', host: 'my-uid', joined: ['ali', 'sara']));
      store.remoteGames.assignAll([
        _game('other', host: 'omar', joined: ['ali']),
        _game('mine', host: 'my-uid', joined: ['ali', 'sara']),
      ]);
      store.syncFriends([_entry('sara', 'friends')]);
      expect([for (final s in store.suggestedFriends) (s.player.id, s.together)],
          [('ali', true), ('omar', false)]);

      await show(tester, const FriendsScreen());
      await tester.tap(find.text('Find'));
      await tester.pumpAndSettle();
      expect(find.text('Your game at Club mine'), findsOneWidget);
      await tester.tap(find.text('Add').first);
      await tester.pump(const Duration(seconds: 1));
      expect(store.getFriendStatus('ali'), 'pending_out');
      expect(find.text('Name ali'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('search finds players to add, and says when it finds none or fails', (tester) async {
    final search = _FakeSearch();
    PlayerSearchService.instance = search;
    addTearDown(() => PlayerSearchService.instance = PlayerSearchService());
    await show(tester, const FriendsScreen());
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();

    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
    }

    await type('a');
    expect(search.asked, isEmpty);
    await tester.enterText(find.byType(TextField), 'al');
    await tester.pump(const Duration(milliseconds: 100));
    await type('ali ');
    expect(search.asked, ['ali']); // once typing stops
    await tester.tap(find.text('Add'));
    await tester.pump(const Duration(seconds: 1));
    expect(store.getFriendStatus('ali'), 'pending_out');
    expect(find.text('Sent'), findsOneWidget); // stays in the results
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await type('nobody');
    expect(find.text('No players found'), findsOneWidget);
    await type('down');
    expect(find.text('No connection.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Find players'), findsOneWidget);
  });

  testWidgets('a chat closes for writing when the friendship ends', (tester) async {
    await show(tester, const SizedBox());
    Get.toNamed('/chat', arguments: {'userId': 'ali', 'title': 'Ali', 'type': 'friend'});
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget); // the list is still loading
    store.syncFriends([_entry('ali', 'friends')]);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    store.syncFriends([]);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining("aren't friends"), findsOneWidget);
  });
}
