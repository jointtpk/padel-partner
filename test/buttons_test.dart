import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/messages.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/friend.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/navigation.dart';
import 'package:padel_partner/core/widgets/circle_icon_button.dart';
import 'package:padel_partner/core/widgets/friend_button.dart';
import 'package:padel_partner/core/widgets/resend_code_button.dart';
import 'package:padel_partner/screens/host/host_screen.dart';
import 'package:padel_partner/screens/sign_up/sign_up_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Game _game({bool auto = false}) => Game(
      id: 'g_1', club: 'Padel Up', area: 'PECHS', when: 'Saturday',
      time: '6:30 AM', duration: '90 min', level: 'Rookie', levelKey: 'rookie',
      price: 1000, spots: 3, total: 4, hostId: 'me', playerIds: const ['me'],
      vibe: 'Social', court: 'Court 1 · Outdoor', weather: '—', hostUid: 'host',
      hostSnapshot: kMe.copyWith(name: 'Sana Host'), autoApprove: auto,
      startsAt: DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
    );

/// Counts how often a page was opened.
class _Opened extends NavigatorObserver {
  final names = <String?>[];
  @override
  void didPush(Route route, Route? previous) => names.add(route.settings.name);
}

void main() {
  late AppController store;
  late _Opened opened;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = Get.put(AppController(), permanent: true);
    opened = _Opened();
  });
  tearDown(Get.reset);

  Future<void> start(WidgetTester tester, String route) async {
    // Wide, because the test font is much wider than the app's.
    tester.view.physicalSize = const Size(2400, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      initialRoute: route,
      getPages: AppPages.routes,
      navigatorObservers: [opened],
    ));
    await tester.pumpAndSettle();
  }

  Finder tab(String label) => find.bySemanticsLabel(label);
  final back = find.byIcon(Icons.arrow_back);

  Future<void> messagesGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  }

  group('sign up and sign in', () {
    testWidgets('no back button on the first page, and Send code says what is missing',
        (tester) async {
      await start(tester, Routes.signUp);
      expect(back, findsNothing);
      await tester.tap(find.text('Send code →'));
      await tester.pumpAndSettle();
      expect(
          find.text('Please add your full name, your date of birth and a valid email.'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Zara Ahmad');
      await tester.pumpAndSettle();
      expect(find.textContaining('Please add'), findsNothing);
    });

    testWidgets('says so when the code could not be sent', (tester) async {
      await start(tester, Routes.signUp);
      final ctrl = Get.find<SignUpController>();
      await tester.enterText(find.byType(TextField).first, 'Zara Ahmad');
      await tester.enterText(find.byType(TextField).last, 'zara@example.com');
      ctrl.dob.value = DateTime(2000);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send code →'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    });

    testWidgets('back shows only on steps that have one before them', (tester) async {
      await start(tester, Routes.signUp);
      final ctrl = Get.find<SignUpController>();
      for (final (step, shown) in [(1, false), (2, true), (3, false), (4, true)]) {
        ctrl.step.value = step;
        await tester.pumpAndSettle();
        expect(back, shown ? findsOneWidget : findsNothing, reason: 'step $step');
      }
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(ctrl.step.value, 3);
      // The phone's own back button does the same.
      ctrl.step.value = 2;
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(ctrl.step.value, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('sign in has no back button either', (tester) async {
      await start(tester, Routes.signIn);
      expect(back, findsNothing);
      await tester.tap(find.text('Send code →'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email.'), findsOneWidget);
    });

    testWidgets('a new code can only be asked for every 30 seconds', (tester) async {
      var sent = 0;
      await tester.pumpWidget(MaterialApp(
        home: ResendCodeButton(busy: false, onResend: () async => ++sent > 0),
      ));
      final button = find.byType(ResendCodeButton);
      await tester.tap(button);
      expect(sent, 0);
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('RESEND CODE'), findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button);
      await tester.tap(button);
      expect(sent, 1);
      expect(find.text('RESEND CODE IN 30S'), findsOneWidget);
    });
  });

  group('bottom bar', () {
    testWidgets('pressing the tab you are on does nothing', (tester) async {
      await start(tester, Routes.home);
      for (var i = 0; i < 5; i++) {
        await tester.tap(tab('Home').last);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(opened.names, [Routes.home]);
    });

    testWidgets('tabs replace each other, and back goes home', (tester) async {
      await start(tester, Routes.home);
      for (final (label, route) in [
        ('Browse', Routes.browse), ('Me', Routes.profile), ('Messages', Routes.inbox),
        ('Browse', Routes.browse), ('Me', Routes.profile), ('Browse', Routes.browse),
      ]) {
        await tester.tap(tab(label).last);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(tab(label).last, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, route);
      }
      expect(opened.names, hasLength(7));
      // The page still works after being opened again.
      await tester.enterText(find.byType(TextField), 'padel');
      await tester.pumpAndSettle();

      goBack();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, Routes.home);
      expect(Get.key.currentState!.canPop(), isFalse);
    });
  });

  group('back', () {
    testWidgets('works while a message is showing', (tester) async {
      await start(tester, Routes.home);
      Get.toNamed(Routes.friends);
      await tester.pumpAndSettle();
      showNote(message: 'Saved');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pump(const Duration(seconds: 1));
      expect(Get.currentRoute, Routes.home);
      await messagesGone(tester);
    });

    testWidgets('is not offered when nothing is under the page', (tester) async {
      await start(tester, Routes.friends);
      expect(find.byType(PageBackButton), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
    });
  });

  group('asking to join', () {
    testWidgets('can only be pressed once, then says that it was sent', (tester) async {
      store.remoteGames.add(_game());
      await start(tester, Routes.home);
      Get.toNamed(Routes.detail, arguments: _game());
      await tester.pumpAndSettle();
      expect(find.textContaining('Request to join'), findsOneWidget);

      store.joining.add('g_1'); // the server is being asked
      await tester.pumpAndSettle();
      expect(find.textContaining('Request to join'), findsNothing);
      await tester.tap(find.text('Sending request…'));
      expect(await store.requestJoin('g_1'), isNull);
      expect(store.joining, {'g_1'});

      store.joining.clear();
      store.bookings.add(const Booking(gameId: 'g_1', status: 'pending'));
      await tester.pumpAndSettle();
      expect(find.text('Request sent'), findsOneWidget);
    });

    testWidgets('can be tried again after it failed', (tester) async {
      await start(tester, Routes.home);
      expect(await store.requestJoin('g_1'), isNull);
      expect(store.joining, isEmpty);
      await messagesGone(tester);
    });
  });

  testWidgets('a friend request can only be sent once', (tester) async {
    store.friends.add(const FriendEntry(userId: 'ali', status: 'pending_out'));
    await tester.pumpWidget(const GetMaterialApp(
        home: Scaffold(body: FriendButton(uid: 'ali', name: 'Ali'))));
    await tester.tap(find.text('Sent'));
    await tester.pumpAndSettle();
    expect(Get.isSnackbarOpen, isFalse);
  });

  testWidgets('pressing Continue twice while hosting moves on one step', (tester) async {
    await start(tester, Routes.home);
    Get.toNamed(Routes.host);
    await tester.pumpAndSettle();
    final ctrl = Get.find<HostController>();
    // Pressing it with something missing says so once, not once per press.
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Hold up'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Hold up'), findsNothing);

    ctrl.club.value = 'Padel Up';
    ctrl.area.value = 'PECHS';
    ctrl.court.value = 'Court 1';
    ctrl.selectedWhen.value = 1;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(ctrl.step.value, 2);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(ctrl.step.value, 3);
    // The phone's own back button goes back one step, not out of the form.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(ctrl.step.value, 2);
    expect(Get.currentRoute, Routes.host);
  });

  testWidgets('the spinner covers the page until the work is done', (tester) async {
    await start(tester, Routes.home);
    final work = whileBusy(() => Future.delayed(const Duration(seconds: 2), () => 7));
    await tester.pump(const Duration(seconds: 1));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(await work, 7);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(Get.currentRoute, Routes.home);
  });
}
