import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/core/models/padel_score.dart';
import 'package:padel_partner/core/models/tournament.dart';
import 'package:padel_partner/core/scene/moving.dart';
import 'package:padel_partner/core/scene/pictures.dart';
import 'package:padel_partner/core/services/deep_link_service.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/screens/tournaments/score_screen.dart';
import 'package:padel_partner/screens/tournaments/tournament_form_screen.dart';
import 'package:padel_partner/screens/tournaments/tournament_screen.dart';
import 'package:padel_partner/screens/tournaments/tournament_widgets.dart';
import 'package:padel_partner/screens/tournaments/tournaments_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

void main() {
  group('scoring, same cases as the server', () {
    final cases = jsonDecode(File('test/shared/scoring_cases.json').readAsStringSync()) as List;
    for (final c in cases.cast<Map<String, dynamic>>()) {
      test(c['name'], () {
        final s = PadelScore.of(c['points'] as String,
            ScoringRules.fromMap(c['scoring'] as Map<String, dynamic>));
        expect([
          for (final x in s.sets)
            {'a': x.a, 'b': x.b, if (x.ta != null) 'ta': x.ta, if (x.tb != null) 'tb': x.tb, if (x.isSuper) 'super': true},
        ], c['sets']);
        expect([s.gamesA, s.gamesB], c['games']);
        expect([s.pointsA, s.pointsB], c['current']);
        expect(s.winner, c['winner']);
      });
    }

    test('points are called the padel way', () {
      String call(String points, [String deuce = 'advantage']) {
        final s = PadelScore.of(points, ScoringRules(deuce: deuce));
        return '${s.pointLabel('a')}-${s.pointLabel('b')} ${s.situation ?? ''}'.trim();
      }

      expect(call(''), '0-0');
      expect(call('aab'), '30-15');
      expect(call('aaabbb'), '40-40 Deuce');
      expect(call('aaabbba'), 'AD-40');
      expect(call('aaabbbab'), '40-40 Deuce');
      expect(call('aaabbb', 'golden'), '40-40 Golden point');
      expect(call('aaabbbabab', 'star'), '40-40 Star point');
      expect(call('${'aaaabbbb' * 6}aab'), '2-1 Tie-break, first to 7');
    });
  });

  test('details survive the trip to the server and back', () {
    final d = sampleDetails();
    expect(TournamentDetails.fromMap(d.toMap()).toMap(), d.toMap());
    expect(d.dates, '2 to 3 Jan 2027');
    expect(d.matchSlots, 2 * 12 * 2);
    expect(sampleDetails(dayStart: '18:00', dayEnd: '01:00').matchSlots, 2 * 7 * 2);
  });

  test('match counts agree with the draw', () {
    expect(TournamentFormat.knockout.matchCount(13), 12);
    expect(TournamentFormat.league.matchCount(12), 66);
    expect(TournamentFormat.groups.matchCount(6), 9);
    expect(TournamentFormat.groups.matchCount(32), 63);
  });

  test('tournament links', () {
    final url = DeepLinkService.tournamentUrl('t_abc', code: 'ABCD2345');
    expect(DeepLinkService.tournamentLink(Uri.parse(url)), (id: 't_abc', code: 'ABCD2345'));
    expect(DeepLinkService.tournamentLink(Uri.parse('padelpartner://tournament?id=t_abc')),
        (id: 't_abc', code: null));
    for (final bad in ['https://evil.test/t/t_abc', 'padelpartner://join?id=x', 'padelpartner://tournament?id=a/b', 'padelpartner://tournament']) {
      expect(DeepLinkService.tournamentLink(Uri.parse(bad)), null, reason: bad);
    }
  });

  group('screens', () {
    late FakeTournaments fake;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      TournamentService.instance = fake = FakeTournaments();
      Get.put(AppController());
    });
    tearDown(Get.reset);

    Future<void> show(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GetMaterialApp(home: screen));
      await tester.pumpAndSettle();
    }

    testWidgets('quick taps each count, and undo takes one back', (tester) async {
      await show(tester, const ScoreScreen(id: 'cup', matchId: 'k1_0'));
      expect(find.text('Undo last point'), findsNothing); // k1_0 is finished
      await show(tester, const SizedBox());
      await show(tester, const ScoreScreen(id: 'cup', matchId: 'k1_1'));
      final before = fake.pointsOf('k1_1');
      final button = find.text('Point to').first;
      await tester.tap(button);
      await tester.tap(button); // before the first one is stored
      await tester.pump();
      expect(fake.writes, ['${before}a', '${before}aa']);
      await tester.tap(find.text('Undo last point'));
      expect(fake.writes.last, '${before}a');
      await tester.pumpAndSettle();
    });

    testWidgets('finishing sends the points to the server', (tester) async {
      fake.setPoints('k1_1', 'aaaa' * 11 + 'aaa');
      await show(tester, const ScoreScreen(id: 'cup', matchId: 'k1_1'));
      await tester.tap(find.text('Point to').first);
      await tester.pumpAndSettle();
      expect(find.text('Point to'), findsNothing);
      await tester.tap(find.textContaining('won. Confirm'));
      await tester.pumpAndSettle();
      expect(fake.calls.single.$1, 'finishMatch');
      expect(fake.calls.single.$2['points'], 'aaaa' * 12);
    });

    testWidgets('people following see the score but no buttons', (tester) async {
      fake.uid = 'someone';
      await show(tester, const ScoreScreen(id: 'cup', matchId: 'k1_1'));
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Point to'), findsNothing);
      expect(find.byTooltip('More for this match'), findsNothing);
      fake.setPoints('k1_1', '${fake.pointsOf('k1_1')}aaaa');
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
    });

    testWidgets('the bracket names who comes from where', (tester) async {
      await show(tester, const TournamentScreen(id: 'cup'));
      await tester.tap(find.text('Bracket'));
      await tester.pumpAndSettle();
      expect(find.text('Winner of semi-final 2'), findsOneWidget);
      expect(tester.takeException(), null);
    });

    testWidgets('anyone can create, until the server says it needs Pro', (tester) async {
      await show(tester, const TournamentsScreen());
      expect(find.text('Create'), findsOneWidget);
      fake.setNeedsPro(true);
      await tester.pumpAndSettle();
      expect(find.text('Create'), findsNothing); // Pro isn't on sale here
      expect(find.text('Enter a code'), findsOneWidget);
    });

    testWidgets('the organiser finds where to keep the score', (tester) async {
      fake.setPoints('k1_1', '');
      await show(tester, const TournamentScreen(id: 'cup'));
      expect(find.text('You are scoring'), findsOneWidget);
      expect(find.text('Continue scoring'), findsWidgets);
      await show(tester, const SizedBox());
      fake.uid = 'someone';
      await show(tester, const TournamentScreen(id: 'cup'));
      expect(find.text('Continue scoring'), findsNothing);
      expect(find.text('Scoreboard on the web'), findsNothing); // off, so nothing to see
      fake.webScores = true;
      fake.setPoints('k1_1', 'a');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scoreboard on the web'));
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsNothing);
      expect(find.text(DeepLinkService.tournamentUrl('cup')), findsOneWidget);
    });

    testWidgets('the web address shows only once the scores are on the web', (tester) async {
      await show(tester, const TournamentScreen(id: 'signup')); // invite-only
      await tester.tap(find.text('Scoreboard on the web'));
      await tester.pumpAndSettle();
      final url = find.text(DeepLinkService.tournamentUrl('signup')); // without the code
      expect(url, findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(fake.calls.single.$1, 'setWebScores');
      expect(fake.calls.single.$2, {'on': true});
      expect(url, findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(url, findsNothing);
    });

    testWidgets('the pictures move, also for the champions', (tester) async {
      scenesMove = true;
      addTearDown(() => scenesMove = false);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> run(Widget screen) async {
        await tester.pumpWidget(GetMaterialApp(home: screen));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), null);
        await tester.pumpWidget(const SizedBox());
      }

      await run(const TournamentsScreen());
      await run(const ScoreScreen(id: 'cup', matchId: 'k1_0'));
      await run(const Scaffold(
        body: TournamentHeader(
          title: 'Winter Cup',
          champion: 'Ali Khan & Sana Tariq',
          picture: TurningTrophy(size: Size(118, 126), shine: true),
        ),
      ));
    });

    testWidgets('list, form and registration fit with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await show(tester, const TournamentsScreen());
      expect(find.text('Ramadan Night League'), findsOneWidget);
      await show(tester, const TournamentFormScreen());
      await show(tester, const TournamentScreen(id: 'signup'));
      await tester.scrollUntilVisible(find.text('Make the draw'), 200,
          scrollable: find.byType(Scrollable).first);
      await show(tester, const SizedBox());
      await show(tester, const TournamentScreen(id: 'groups'));
      await tester.tap(find.text('Table'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
    });
  });
}
