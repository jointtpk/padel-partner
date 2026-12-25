import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/models/line_up.dart';
import 'package:padel_partner/core/services/state_storage.dart';
import 'package:padel_partner/core/widgets/avatar_widget.dart';
import 'package:padel_partner/core/widgets/court_diagram.dart';
import 'package:padel_partner/core/widgets/friend_button.dart';
import 'package:padel_partner/screens/detail/detail_screen.dart';
import 'package:padel_partner/screens/join/join_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _host = kMe.copyWith(name: 'Sana Host', initials: 'SH');
final _ali = kMe.copyWith(name: 'Ali Joiner', initials: 'AJ');

Game _game({List<String> joined = const [], bool published = true}) => Game(
      id: 'g_1', club: 'Saturday morning Padel', area: 'PECHS',
      when: 'Saturday', time: '6:30 AM', duration: '90 min', level: 'Rookie',
      levelKey: 'rookie', price: 1013, spots: 3 - joined.length, total: 4,
      hostId: 'me', playerIds: ['me', ...joined], vibe: 'Social',
      court: 'Tapmad · Outdoor', weather: '—', hostSnapshot: _host,
      hostUid: published ? 'host-uid' : null,
      startsAt: DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
      playerSnapshots: {for (final id in joined) id: _ali},
    );

void main() {
  group('places on the court', () {
    test('everyone in the game has one before the host arranges anything', () {
      expect(lineUpOf(_game()), ['me', null, null, null]);
      expect(lineUpOf(_game(joined: ['ali'])), ['me', 'ali', null, null]);
    });

    test("follow the host's arrangement, with newcomers in the open places", () {
      final game = _game(joined: ['ali', 'bo']);
      expect(lineUpOf(game, {'me': 3, 'ali': 0}), ['ali', 'bo', null, 'me']);
    });

    test('ignore places that are taken, off the court or of someone who left', () {
      final game = _game(joined: ['ali']);
      expect(lineUpOf(game, {'gone': 0, 'me': 9, 'ali': -1}), ['me', 'ali', null, null]);
      expect(lineUpOf(game, {'me': 2, 'ali': 2}), ['ali', null, 'me', null]);
    });

    test('moving a player swaps with whoever is there', () {
      expect(movedInLineUp(['me', 'ali', null, null], 'me', 1), {'ali': 0, 'me': 1});
      expect(movedInLineUp(['me', 'ali', null, null], 'me', 3), {'ali': 1, 'me': 3});
    });

    test('arrive with the game, but are not sent when the game is saved', () {
      final game = Game.fromMap({..._game().toMap(), 'positions': {'me': 2, 'x': 'bad'}});
      expect(game.positions, {'me': 2});
      expect(game.toMap(), isNot(contains('positions')));
    });
  });

  group('game page', () {
    late AppController store;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      store = Get.put(AppController());
    });
    tearDown(Get.reset);

    Future<void> open(WidgetTester tester, Game game) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // The test font is much wider than the app's.
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(GetMaterialApp(
        home: const SizedBox(),
        getPages: [GetPage(name: '/detail', page: () => const DetailScreen())],
      ));
      Get.toNamed('/detail', arguments: game);
      await tester.pumpAndSettle();
    }

    Finder onCourt(Type type) =>
        find.descendant(of: find.byType(CourtDiagram), matching: find.byType(type));
    Iterable<String> names(WidgetTester tester) => tester
        .widgetList<AvatarWidget>(onCourt(AvatarWidget))
        .map((a) => a.player.name);

    testWidgets('shows the host to other players, and approved players as they join',
        (tester) async {
      store.remoteGames.add(_game());
      await open(tester, _game());
      expect(names(tester), ['Sana Host']);
      expect(onCourt(EmptySlotWidget), findsNWidgets(3));
      // They can't arrange the line-up, so nothing invites a tap.
      expect(find.descendant(of: find.byType(CourtDiagram), matching: find.text('+')),
          findsNothing);

      store.remoteGames.assignAll([_game(joined: ['ali'])]);
      await tester.pumpAndSettle();
      expect(names(tester), ['Sana Host', 'Ali Joiner']);
      expect(find.text('2 spots left'), findsOneWidget);

      store.remoteGames.assignAll([
        _game(joined: ['ali']).copyWith(positions: {'ali': 0, 'me': 3}),
      ]);
      await tester.pumpAndSettle();
      expect(names(tester), ['Ali Joiner', 'Sana Host']);
    });

    testWidgets('lets the host move a player by tapping a place', (tester) async {
      final game = _game(joined: ['ali'], published: false);
      store.hostedGames.add(game);
      await open(tester, game);
      expect(names(tester), ['Sana Host', 'Ali Joiner']);

      await tester.tap(onCourt(EmptySlotWidget).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Currently in position 1'));
      await tester.pumpAndSettle();
      expect(store.courtLineUp(game), [null, 'ali', null, 'me']);
      expect(names(tester), ['Ali Joiner', 'Sana Host']);
      // There is no database here, and the host is told.
      expect(find.text("Couldn't save the line-up"), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('players stay where the host put them after a restart', (tester) async {
      final game = _game(joined: ['ali']);
      store.hostedGames.add(game); // from the phone, without places
      store.remoteGames.add(game.copyWith(positions: {'me': 3, 'ali': 2}));
      await open(tester, game);
      expect(store.courtLineUp(game), [null, null, 'ali', 'me']);
      expect(names(tester), ['Ali Joiner', 'Sana Host']);
    });

    testWidgets('a friend icon on other players, also the host, but not on me', (tester) async {
      store.friends.add(const FriendEntry(userId: 'ali', status: 'friends'));
      store.remoteGames.add(_game(joined: ['ali']));
      await open(tester, _game());
      expect(onCourt(FriendButton), findsNWidgets(2));

      final add = find.descendant(
          of: find.byType(CourtDiagram),
          matching: find.byIcon(Icons.person_add_alt_1_rounded));
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(store.getFriendStatus('host-uid'), 'pending_out');
      expect(store.getFriendStatus('me'), 'none');
      expect(add, findsNothing);
      expect(find.text('Friend request sent to Sana Host.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    group('invites', () {
      Future<void> openAsHost(WidgetTester tester, Game game) async {
        store.hostedGames.assignAll([game]);
        registerRemotePlayer(_ali.copyWith(id: 'ali'));
        registerRemotePlayer(_ali.copyWith(id: 'bo', name: 'Bo Friend'));
        store.friends.assignAll(const [
          FriendEntry(userId: 'ali', status: 'friends'),
          FriendEntry(userId: 'bo', status: 'friends'),
          FriendEntry(userId: 'me2', status: 'pending_in'),
        ]);
        await open(tester, game);
      }

      testWidgets('an open place offers friends who are not in the game yet',
          (tester) async {
        await openAsHost(tester, _game(joined: ['ali'], published: false));
        await tester.tap(find.text('+').first);
        await tester.pumpAndSettle();
        expect(find.text('Invite to position 3'), findsOneWidget);
        expect(find.byKey(const ValueKey('invite bo')), findsOneWidget);
        expect(find.byKey(const ValueKey('invite ali')), findsNothing);
        expect(find.text('Invite'), findsOneWidget);
        expect(find.text('Invite someone else'), findsOneWidget);

        store.invitedFriends['g_1'] = {'bo'};
        await tester.pumpAndSettle();
        expect(find.text('Invited, no answer yet'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
      });

      testWidgets('a taken place only offers to move players', (tester) async {
        await openAsHost(tester, _game(joined: ['ali'], published: false));
        await tester.tap(onCourt(AvatarWidget).first);
        await tester.pumpAndSettle();
        expect(find.text('Assign player to position 1'), findsOneWidget);
        expect(find.byKey(const ValueKey('invite bo')), findsNothing);
      });

      testWidgets('an invited player can accept or decline', (tester) async {
        store.remoteGames.add(_game());
        await open(tester, _game());
        expect(find.textContaining('Request to join'), findsOneWidget);
        store.myInvites.add('g_1');
        await tester.pumpAndSettle();
        expect(find.text('Sana Host invited you to this game'), findsOneWidget);
        expect(find.textContaining('Accept'), findsOneWidget);
        expect(find.text('Decline'), findsOneWidget);

        store.remoteGames.assignAll([_game(joined: ['a', 'b', 'c'])]);
        await tester.pumpAndSettle();
        expect(find.text('Game is full'), findsOneWidget);
        expect(find.textContaining('Accept'), findsNothing);
      });

      test("the server's places win once an invited friend is in", () {
        store.hostedGames.assignAll([_game()]);
        store.courtPositions['g_1'] = {'me': 1};
        final joined = _game(joined: ['ali']).copyWith(positions: {'me': 1, 'ali': 3});
        store.remoteGames.assignAll([joined]);
        store.syncHostedLineUps([joined]);
        expect(store.courtLineUp(joined), [null, 'me', null, 'ali']);
      });
    });

    testWidgets('a bar keeps the top buttons off what scrolls under them',
        (tester) async {
      await open(tester, _game());
      double shown() => tester
          .widget<Container>(find.byKey(const ValueKey('top bar')))
          .color!
          .a;
      expect(shown(), 0);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(shown(), 1);
    });

    testWidgets('the friend button never covers a player, also on a small phone',
        (tester) async {
      final long = _host.copyWith(
          name: 'Muhammad Taqi Ribnerez', handle: '@muhammadtaqiribnerez', isPro: true, games: 128);
      final game = _game().copyWith(hostSnapshot: long);
      store.friends.add(const FriendEntry(userId: 'host-uid', status: 'friends'));
      store.remoteGames.add(game);
      await open(tester, game);
      tester.view.physicalSize = const Size(320 * 3, 1600 * 3);
      await tester.pumpAndSettle(); // also fails if anything sticks out

      final buttons = find.widgetWithText(FriendButton, 'Friends');
      expect(buttons, findsNWidgets(2)); // the players list and the host card
      for (final button in buttons.evaluate()) {
        final area = tester.getRect(find.byWidget(button.widget));
        for (final text in [long.name, long.handle, 'HOST', '128 games played']) {
          for (final e in find.text(text).evaluate()) {
            expect(tester.getRect(find.byWidget(e.widget)).overlaps(area), isFalse, reason: text);
          }
        }
      }
    });

    testWidgets("the host's own place has no friend icon, and moving still works",
        (tester) async {
      final game = _game(joined: ['ali'], published: false);
      store.hostedGames.add(game);
      await open(tester, game);
      expect(onCourt(FriendButton), findsOneWidget);
      await tester.tap(onCourt(AvatarWidget).last); // the middle of the avatar
      await tester.pumpAndSettle();
      expect(find.text('Assign player to position 2'), findsOneWidget);
      expect(store.getFriendStatus('ali'), 'none');
    });

    test('a game hosted with an older version loads with its players', () async {
      final saved = _game(joined: ['ali']).toMap();
      expect(saved, isNot(contains('positions')));
      await StateStorage.saveHostedGames([Game.fromMap(saved)]);
      final game = (await StateStorage.loadHostedGames()).single;
      expect(lineUpOf(game), ['me', 'ali', null, null]);
    });

    testWidgets('the host sees who joined on their own, also when editing', (tester) async {
      final game = _game(published: false);
      store.hostedGames.add(game);
      await open(tester, game);
      expect(names(tester), ['Sana Host']);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      store.syncHostedLineUps([_game(joined: ['ali'])]);
      await tester.scrollUntilVisible(find.text('Save changes'), 200,
          scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle(const Duration(seconds: 3));
      final after = store.hostedGames.single;
      expect(after.playerIds, ['me', 'ali']);
      expect([after.spots, after.total], [2, 4]);
      // It didn't move, so nobody should be told that it did.
      expect([after.when, after.startsAt], [game.when, game.startsAt]);
      expect(names(tester), ['Sana Host', 'Ali Joiner']);
    });

    testWidgets("the ticket shows the host and me once I'm in", (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GetMaterialApp(
        home: const SizedBox(),
        getPages: [GetPage(name: '/join', page: () => const JoinScreen())],
      ));
      Get.toNamed('/join', arguments: _game());
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Sana'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Open'), findsNWidgets(2));
    });

    testWidgets("editing a game keeps the approved players' places", (tester) async {
      final game = _game(joined: ['ali'], published: false);
      store.hostedGames.add(game);
      await open(tester, game);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('4 players total'), 200,
          scrollable: find.byType(Scrollable).last);
      expect(find.text('4 players total'), findsOneWidget);
    });
  });
}
