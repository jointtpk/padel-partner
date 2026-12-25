import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/screens/match_finished/match_finished_screen.dart';
import 'package:padel_partner/screens/sign_up/sign_up_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

// Long, but real, names: what runs into its neighbour on a small phone.
final _me = kMe.copyWith(name: 'Shahzadi Noor-ul-Huda Chaudhry', handle: '@shahzadi.noorulhuda', city: 'Rahim Yar Khan', games: 128, isPro: true);
final _players = [
  for (final (i, name) in ['Muhammad Abdul-Rehman Siddiqui', 'Syeda Fatima-tuz-Zahra Bukhari', 'Khawaja Ghulam Mustafa Kamal'].indexed)
    _me.copyWith(id: 'p$i', name: name, handle: '@player_number_${i}_karachi'),
];

Game _game(String id, {bool mine = false}) => Game(
      id: id, club: 'Islamabad Padel & Racquet Sports Complex',
      area: 'DHA Phase 8 Extension, Karachi', when: 'Wednesday', time: '10:30 PM',
      duration: '120 min', level: 'Regular', levelKey: _me.tier, price: 12500,
      spots: 1, total: 4, hostId: mine ? 'me' : 'p0', hostUid: mine ? null : 'p0',
      hostSnapshot: mine ? _me : _players[0], playerIds: [mine ? 'me' : 'p0', 'p1', 'p2'],
      playerSnapshots: {'p1': _players[1], 'p2': _players[2]}, vibe: 'Competitive',
      court: 'Championship Court 12 · Outdoor', weather: '—', hot: true,
      startsAt: DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = FakeTournaments();
    final store = Get.put(AppController(), permanent: true);
    await pumpEventQueue();
    _players.forEach(registerRemotePlayer);
    store.currentUser.value = _me;
    store.remoteGames.assignAll([_game('g1'), _game('g2')]);
    store.hostedGames.assignAll([_game('mine', mine: true)]);
    store.bookings.assignAll(const [
      Booking(gameId: 'g1', status: 'pending'),
      Booking(gameId: 'mine', status: 'hosting'),
    ]);
    store.friends.assignAll(const [
      FriendEntry(userId: 'p0', status: 'friends'),
      FriendEntry(userId: 'p1', status: 'pending_in'),
      FriendEntry(userId: 'p2', status: 'pending_out'),
    ]);
    store.invitedFriends['mine'] = {'p0'};
    store.requests['mine'] = const [
      JoinRequest(userId: 'p0', when: '25 minutes ago', note: 'I can bring extra rackets and balls.'),
    ];
    const message = ChatMessage(from: 'p0', text: 'Is the court confirmed for tomorrow evening?', t: '10:35 PM');
    store.gameChats['g1'] = [message];
    store.friendChats['p0'] = [message];
  });
  tearDown(Get.reset);

  /// Opens [route] on a small phone and scrolls through it. A row or column
  /// whose contents don't fit fails the test.
  void fits(String route, {String? name, Object? Function()? arguments, VoidCallback? then, String? tap}) =>
      testWidgets('${name ?? route} fits a small phone', (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // The test font is about twice as wide as the app's.
        tester.platformDispatcher.textScaleFactorTestValue = 0.5;
        addTearDown(tester.platformDispatcher.clearAllTestValues);

        Future<void> settle() async {
          for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 250));
          }
        }

        await tester.pumpWidget(
            GetMaterialApp(home: const Scaffold(), getPages: AppPages.routes));
        Get.toNamed(route, arguments: arguments?.call());
        await settle();
        then?.call();
        if (tap != null) await tester.tap(find.text(tap).last);
        await settle();
        final lists = find.byWidgetPredicate((w) =>
            w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);
        for (var i = 0; i < 4 && lists.evaluate().isNotEmpty; i++) {
          await tester.drag(lists.last, const Offset(0, -400), warnIfMissed: false);
          await settle();
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });

  fits(Routes.signIn);
  for (var step = 1; step <= 4; step++) {
    fits(Routes.signUp, name: 'sign-up step $step',
        then: () => Get.find<SignUpController>().step.value = step);
  }
  for (var step = 1; step <= 3; step++) {
    fits(Routes.matchFinished, name: 'match finished step $step', arguments: () => _game('g1'),
        then: () => Get.find<MatchFinishedController>().step.value = step);
  }
  fits(Routes.home);
  fits(Routes.browse);
  fits(Routes.detail, name: 'game', arguments: () => _game('g2'));
  fits(Routes.detail, name: 'own game', arguments: () => _game('mine', mine: true));
  fits(Routes.detail, name: 'editing a game', arguments: () => _game('mine', mine: true), tap: 'Edit');
  fits(Routes.detail, name: 'inviting to a place', arguments: () => _game('mine', mine: true), tap: '+');
  fits(Routes.host);
  fits(Routes.requests);
  fits(Routes.join, arguments: () => _game('g1'));
  fits(Routes.inbox);
  fits(Routes.inbox, name: 'friends inbox', tap: 'Friends');
  fits(Routes.chat, arguments: () => {'gameId': 'g1', 'title': _game('g1').club});
  for (var tab = 0; tab < 3; tab++) {
    fits(Routes.friends, name: 'friends tab $tab', arguments: () => tab);
  }
  fits(Routes.profile, name: 'own profile');
  fits(Routes.profile, name: "another player's profile", arguments: () => _players[0]);
  fits(Routes.profile, name: 'profile history', tap: 'History');
  fits(Routes.editProfile);
  fits(Routes.subscription);
  fits(Routes.tournaments);
  for (final id in ['cup', 'signup', 'groups']) {
    fits(Routes.tournament, name: 'tournament $id', arguments: () => id);
  }
  fits(Routes.tournamentForm);
  fits(Routes.score, arguments: () => ('cup', 'k1_1'));
}
