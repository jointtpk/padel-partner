// Draws the app's real screens, with made-up players, for the store listings.
// See README.md in this folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/models/player.dart';
import 'package:padel_partner/core/scene/moving.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/core/theme/tokens.dart';
import 'package:padel_partner/core/widgets/court_diagram.dart';
import 'package:padel_partner/screens/host/host_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/court_location_picker_test.dart' show FakeMaps;
import '../../test/tournament_fake.dart';

final _out = Directory(Platform.environment['SHOTS'] ?? 'build/store_screenshots')
  ..createSync(recursive: true);

Player _player(String id, String name, Color color, int wins, int games) => kMe.copyWith(
      id: id, name: name, handle: '@${name.split(' ').first.toLowerCase()}',
      initials: name.split(' ').map((w) => w[0]).join(),
      avatarColor: color, level: 3.1, tier: 'regular', badge: 'Regular',
      city: 'Karachi', wins: wins, games: games,
    );

final _me = _player('me', 'Bilal Ahmed', const Color(0xFFFFC98B), 16, 27);
final _zara = _player('p0', 'Zara Khan', const Color(0xFFA6E5D5), 22, 38);
final _ali = _player('p1', 'Ali Raza', const Color(0xFFD5C7FF), 17, 31);
final _sana = _player('p2', 'Sana Malik', const Color(0xFFFFB8C9), 13, 24);

Game _game(String id, String club, String area, String court, String when, String time,
        {required int price, required String vibe, required List<Player> players, bool hot = false, int days = 1}) =>
    Game(
      id: id, club: club, area: area, when: when, time: time, duration: '90 min',
      level: 'Regular', levelKey: 'regular', price: price, spots: 4 - players.length, total: 4,
      hostId: players.first.id, hostUid: players.first.id == 'me' ? null : players.first.id,
      hostSnapshot: players.first, playerIds: [for (final p in players) p.id],
      playerSnapshots: {for (final p in players.skip(1)) p.id: p},
      vibe: vibe, court: court, weather: '—', hot: hot,
      startsAt: DateTime.now().add(Duration(days: days)).millisecondsSinceEpoch,
    );

final _seaview = _game('g1', 'Seaview Padel', 'DHA Phase 8, Karachi', 'Court 2 · Indoor', 'Tomorrow', '7:00 PM',
    price: 1500, vibe: 'Competitive', players: [_zara, _ali, _sana], hot: true);
final _harbour = _game('g2', 'Harbour Padel Club', 'Clifton, Karachi', 'Court 1 · Outdoor', 'Today', '9:00 PM',
    price: 1500, vibe: 'Social', players: [_me, _zara, _ali], days: 0);
final _baseline = _game('g3', 'Baseline Courts', 'Gulberg, Lahore', 'Court 4 · Outdoor', 'Saturday', '6:30 PM',
    price: 1800, vibe: 'Beginner-friendly', players: [_sana, _ali], days: 3);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    HttpOverrides.global = null; // Google's fonts are downloaded, once.
    final fonts = Directory('build/store_fonts')..createSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => fonts.path);
    GoogleMapsFlutterPlatform.instance = FakeMaps(); // on the first hosting step
    final icons = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
    await (FontLoader('MaterialIcons')
          ..addFont(File(icons).readAsBytes().then((b) => ByteData.sublistView(b))))
        .load();
    for (final w in FontWeight.values.skip(3)) {
      AppFonts.display(12, weight: w);
      AppFonts.body(12, weight: w);
    }
    AppFonts.logo(12, color: Colors.white);
    await GoogleFonts.pendingFonts();
  });

  setUp(() async {
    scenesMove = true;
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = FakeTournaments();
    final store = Get.put(AppController(), permanent: true);
    await pumpEventQueue();
    [_zara, _ali, _sana].forEach(registerRemotePlayer);
    store.currentUser.value = _me;
    store.remoteGames.assignAll([_seaview, _baseline]);
    store.hostedGames.assignAll([_harbour]);
    store.bookings.assignAll(const [Booking(gameId: 'g2', status: 'hosting')]);
    store.friends.assignAll(const [
      FriendEntry(userId: 'p0', status: 'friends'),
      FriendEntry(userId: 'p1', status: 'friends'),
    ]);
    store.requests['g2'] = const [
      JoinRequest(userId: 'p2', when: '2m ago', note: 'Can bring spare balls.'),
    ];
    store.gameChats['g2'] = const [
      ChatMessage(from: 'p0', text: 'Court 1 is ours from 9. I have spare balls.', t: '6:12 PM'),
      ChatMessage(from: 'me', text: 'Coming from Clifton, there by 8:45', t: '6:14 PM'),
      ChatMessage(from: 'p1', text: 'Can someone lend me a racket?', t: '6:20 PM'),
      ChatMessage(from: 'me', text: 'I have two, one is yours', t: '6:21 PM'),
      ChatMessage(from: 'p0', text: 'Great. Losers buy the chai', t: '6:23 PM'),
    ];
  });
  tearDown(() {
    scenesMove = false;
    Get.reset();
  });

  /// Draws the screen at [route], or [child] alone on a clear background.
  void shot(String name, String route,
          {Object? arguments, Widget? child, Future<void> Function(WidgetTester)? then, Size size = const Size(402, 874)}) =>
      testWidgets(name, (tester) async {
        debugDisableShadows = false;
        tester.view
          ..physicalSize = size * 3
          ..devicePixelRatio = 3
          ..padding = const FakeViewPadding(top: 62 * 3, bottom: 24 * 3)
          ..viewPadding = const FakeViewPadding(top: 62 * 3, bottom: 24 * 3);
        addTearDown(tester.view.reset);
        Future<void> run(int frames) async {
          for (var i = 0; i < frames; i++) {
            await tester.pump(const Duration(milliseconds: 33));
          }
        }

        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: GetMaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(useMaterial3: true),
            home: child ?? const Scaffold(),
            getPages: AppPages.routes,
          ),
        ));
        if (child == null) Get.toNamed(route, arguments: arguments);
        await run(90);
        await then?.call(tester);
        await run(60);
        await tester.runAsync(() async {
          final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 3);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('${_out.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        debugDisableShadows = true;
      });

  shot('game', Routes.detail, arguments: _seaview);
  shot('browse', Routes.browse);
  shot('score', Routes.score, arguments: ('cup', 'k1_1'));
  shot('home', Routes.home);
  shot('host', Routes.host, then: (tester) async {
    Get.find<HostController>()
      ..club.value = 'Harbour Padel Club'
      ..area.value = 'Clifton'
      ..step.value = 3;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).first, '6000');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -190));
  });
  shot('chat', Routes.chat, arguments: {'gameId': 'g2', 'title': _harbour.club});
  shot('tournament', Routes.tournament, arguments: 'groups', then: (tester) => tester.tap(find.text('Table')));
  shot('court', '', size: const Size(420, 420),
      child: Material(
          type: MaterialType.transparency,
          child: Center(child: CourtDiagram(slotAssignments: {0: _zara, 1: _ali, 2: _sana}))));
}
