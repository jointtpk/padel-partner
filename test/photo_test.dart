import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' show Blob;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img;
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/photo_picker.dart';
import 'package:padel_partner/core/services/photo_service.dart';
import 'package:padel_partner/core/services/safety_service.dart';
import 'package:padel_partner/core/services/tournament_service.dart';
import 'package:padel_partner/core/widgets/avatar_widget.dart';
import 'package:padel_partner/core/widgets/court_diagram.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tournament_fake.dart';

class _Photos extends PhotoService {
  _Photos(this.saved);
  final Map<String, Uint8List> saved;
  final asked = <String>[];
  bool offline = false;

  @override
  String? get myUid => 'my-uid';

  @override
  Stream<({Uint8List? jpeg, bool fromServer})> read(String uid) async* {
    asked.add(uid);
    yield (jpeg: saved[uid], fromServer: true);
  }

  @override
  Future<void> write(String uid, Uint8List? jpeg) async {
    if (offline) throw TimeoutException('offline');
    jpeg == null ? saved.remove(uid) : saved[uid] = jpeg;
  }
}

Uint8List _jpeg(int r, int g, int b) =>
    img.encodeJpg(img.fill(img.Image(width: 8, height: 8), color: img.ColorRgb8(r, g, b)));

final _hostPhoto = _jpeg(255, 0, 0);
final _aliPhoto = _jpeg(0, 255, 0);
final _myPhoto = _jpeg(0, 0, 255);

final _host = kMe.copyWith(name: 'Sana Host', initials: 'SH');
final _ali = kMe.copyWith(name: 'Ali Joiner', initials: 'AJ');
final _bo = kMe.copyWith(name: 'Bo Plain', initials: 'BP');

final _game = Game(
  id: 'g_1', club: 'KMC Maidan', area: 'PECHS', when: 'Today', time: '11:00 PM',
  duration: '120 min', level: 'Rookie', levelKey: 'rookie', price: 1125,
  spots: 1, total: 4, hostId: 'me', playerIds: const ['me', 'ali', 'bo'],
  vibe: 'Social', court: 'Court 3', weather: '—', hostUid: 'host-uid',
  // The server copies profiles as they are, and every profile's id is 'me'.
  hostSnapshot: _host, playerSnapshots: {'ali': _ali, 'bo': _bo},
  startsAt: DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
);

void main() {
  test('reads a photo in the form each kind of phone gives it', () {
    final jpeg = Uint8List.fromList([255, 216, 255]);
    expect(PhotoService.bytesFrom(Blob(jpeg)), jpeg); // Android
    expect(PhotoService.bytesFrom(<dynamic>[255, 216, 255]), jpeg); // iPhone
    expect(PhotoService.bytesFrom(null), isNull);
  });

  late _Photos photos;
  late AppController store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TournamentService.instance = FakeTournaments();
    PhotoService.instance = photos =
        _Photos({'host-uid': _hostPhoto, 'ali': _aliPhoto, 'my-uid': _myPhoto});
    store = Get.put(AppController(), permanent: true);
    await pumpEventQueue();
    store.currentUser.value = kMe.copyWith(name: 'My Self', initials: 'MS');
    store.remoteGames.assignAll([_game]);
    registerRemotePlayer(_ali.copyWith(id: 'ali'));
    registerRemotePlayer(_bo.copyWith(id: 'bo'));
  });
  tearDown(() {
    SafetyService.instance.blocked.clear();
    PhotoService.instance = PhotoService();
    kRemotePlayers.clear();
    Get.reset();
  });

  Future<void> open(WidgetTester tester, String route, [Object? arguments]) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // The test font is much wider than the app's.
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
        GetMaterialApp(home: const SizedBox(), getPages: AppPages.routes));
    Get.toNamed(route, arguments: arguments);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// The photos inside [where], in order.
  List<Uint8List> shown(WidgetTester tester, Finder where) => [
        for (final i in tester.widgetList<Image>(
            find.descendant(of: where, matching: find.byType(Image))))
          if (i.image case ResizeImage(imageProvider: MemoryImage(:final bytes))) bytes,
      ];

  testWidgets('the line-up shows photos, and initials for who has none', (tester) async {
    await open(tester, Routes.detail, _game);
    final court = find.byType(CourtDiagram);
    expect(shown(tester, court), [_hostPhoto, _aliPhoto]);
    expect(find.descendant(of: court, matching: find.text('BP')), findsOneWidget);
    expect(find.descendant(of: court, matching: find.text('AJ')), findsNothing);
    // Nor is the host, whose id is 'me' in every game, taken for me.
    expect(shown(tester, find.byType(Scaffold)), isNot(contains(_myPhoto)));
  });

  testWidgets('each photo is asked for once', (tester) async {
    await open(tester, Routes.detail, _game);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(photos.asked..sort(), ['ali', 'bo', 'host-uid']);
  });

  testWidgets("a blocked player's photo is hidden", (tester) async {
    await open(tester, Routes.detail, _game);
    await SafetyService.instance.block('ali');
    await tester.pump();
    expect(shown(tester, find.byType(CourtDiagram)), [_hostPhoto]);
  });

  testWidgets('chats and the inbox show photos', (tester) async {
    store.friends.assignAll(const [FriendEntry(userId: 'ali', status: 'friends')]);
    store.friendChats['ali'] = const [ChatMessage(from: 'ali', text: 'Hi', t: '10:35 PM')];
    await open(tester, Routes.chat, {'type': 'friend', 'userId': 'ali', 'title': 'Ali'});
    expect(shown(tester, find.byType(Scaffold)), [_aliPhoto, _aliPhoto]);
    await open(tester, Routes.inbox);
    await tester.tap(find.textContaining('Friend').first);
    await tester.pumpAndSettle();
    expect(shown(tester, find.byType(Scaffold)), contains(_aliPhoto));
  });

  testWidgets('removing my photo brings my initials back', (tester) async {
    await open(tester, Routes.editProfile);
    expect(shown(tester, find.byType(AvatarWidget)), [_myPhoto]);
    await tester.tap(find.text('Remove photo'));
    await tester.pump();
    expect(shown(tester, find.byType(AvatarWidget)), isEmpty);
    expect(photos.saved, contains('my-uid')); // not until it is saved
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(photos.saved, isNot(contains('my-uid')));
    expect(photos.photoOf('my-uid'), isNull);
    expect(photos.iHaveNone.value, isTrue);
  });

  testWidgets('says so if the photo could not be saved, and stays', (tester) async {
    photos.offline = true;
    await open(tester, Routes.editProfile);
    await tester.tap(find.text('Remove photo'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text("Couldn't save your photo"), findsOneWidget);
    expect(find.text('Edit profile'), findsOneWidget);
    expect(photos.photoOf('my-uid'), _myPhoto);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('home asks players without a photo to add one, until closed', (tester) async {
    await open(tester, Routes.home);
    expect(find.text('Add your photo'), findsNothing);
    await photos.saveMine(null);
    await tester.pump();
    expect(find.text('Add your photo'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    expect(find.text('Add your photo'), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('add_photo_closed_v1'), isTrue);
  });

  testWidgets('something that is no picture leaves the initials', (tester) async {
    photos.saved['ali'] = Uint8List.fromList([1, 2, 3]);
    await open(tester, Routes.detail, _game);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.descendant(of: find.byType(CourtDiagram), matching: find.text('AJ')), findsOneWidget);
  });

  testWidgets('a picture becomes a small upright square without its location', (tester) async {
    // Red above blue once turned the way the camera says, plus where it was.
    final picture = img.Image(width: 600, height: 400);
    for (final p in picture) {
      p.x < 300 ? p.setRgb(255, 0, 0) : p.setRgb(0, 0, 255);
    }
    picture.exif.imageIfd.orientation = 6;
    picture.exif.imageIfd['Make'] = 'SecretCamera';
    picture.exif.gpsIfd.setGpsLocation(latitude: 24.86, longitude: 67.0);
    final original = img.encodeJpg(picture);
    expect(latin1.decode(original), contains('SecretCamera'));

    final jpeg = (await tester.runAsync(() => squareJpeg(original)))!;
    final out = img.decodeJpg(jpeg)!;
    expect((out.width, out.height), (320, 320));
    expect(out.exif.gpsIfd.isEmpty, isTrue);
    expect(latin1.decode(jpeg), isNot(contains('SecretCamera')));
    expect(out.getPixel(160, 20).r, greaterThan(200));
    expect(out.getPixel(160, 300).b, greaterThan(200));
  });

  testWidgets('the busiest picture stays under the limit in firestore.rules', (tester) async {
    final noise = img.Image(width: 1024, height: 1024);
    var seed = 1;
    for (final p in noise) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      p.setRgb(seed >> 8 & 255, seed >> 14 & 255, seed >> 20 & 255);
    }
    final png = img.encodePng(noise);
    final jpeg = (await tester.runAsync(() => squareJpeg(png)))!;
    expect(jpeg.length, lessThan(100000));
  });
}
