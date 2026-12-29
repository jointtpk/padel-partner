import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/app_pages.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/app/routes.dart';
import 'package:padel_partner/core/services/backend_service.dart';
import 'package:padel_partner/core/services/deep_link_service.dart';
import 'package:padel_partner/core/widgets/paste_code_button.dart';
import 'package:padel_partner/screens/sign_up/sign_up_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sends codes, and refuses every one that is checked.
class _FakeBackend extends BackendService {
  final calls = <(String, Object?)>[];

  @override
  Future<Map<String, dynamic>> call(String name,
      [Map<String, dynamic> data = const {},
      Duration timeout = const Duration(seconds: 30)]) async {
    calls.add((name, data['code']));
    if (name == 'verifySignInCode') throw const BackendException('Wrong code.');
    return {};
  }
}

void main() {
  late _FakeBackend backend;
  final links = DeepLinkService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Get.put(AppController(), permanent: true);
    final real = BackendService.instance;
    BackendService.instance = backend = _FakeBackend();
    addTearDown(() => BackendService.instance = real);
  });
  tearDown(Get.reset);

  Future<void> start(WidgetTester tester, String route) async {
    // Wide, because the test font is much wider than the app's.
    tester.view.physicalSize = const Size(2400, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        GetMaterialApp(initialRoute: route, getPages: AppPages.routes));
    await tester.pumpAndSettle();
  }

  /// The code boxes have a blinking cursor, so their page never settles.
  Future<void> rest(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  test('reads the code from the email link and nothing else', () {
    String? code(String link) => DeepLinkService.signInCode(Uri.parse(link));
    const page = 'https://padelpartner-74b7d.web.app/code.html';
    expect(code('$page#012345'), '012345');
    expect(code('padelpartner://code?c=012345'), '012345');
    for (final bad in [
      page, '$page#12345', '$page#1234567', '$page#12345a', '$page?c=012345',
      'https://example.com/code.html#012345',
      'https://padelpartner-74b7d.web.app/g/x#012345',
      'padelpartner://code', 'padelpartner://join?c=012345',
    ]) {
      expect(code(bad), isNull, reason: bad);
    }
  });

  // app_links gives that link both when asked for it and in its stream.
  testWidgets('handles the link that opened the app only once', (tester) async {
    const link = 'padelpartner://code?c=123456';
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('com.llfbandit.app_links/messages');
    const events = EventChannel('com.llfbandit.app_links/events');
    messenger.setMockMethodCallHandler(methods, (_) async => link);
    messenger.setMockStreamHandler(
        events, MockStreamHandler.inline(onListen: (_, sink) => sink.success(link)));
    final got = <String>[];
    bool fill(String code) {
      got.add(code);
      return true;
    }

    links.addCodePage(fill);
    addTearDown(() {
      links.removeCodePage(fill);
      links.dispose();
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
    });
    links.init();
    await rest(tester);
    expect(got, ['123456']);
  });

  // Without the hint, phones don't offer the player's own email addresses.
  for (final route in [Routes.signIn, Routes.signUp]) {
    testWidgets('$route asks the phone for saved emails', (tester) async {
      await start(tester, route);
      await tester.showKeyboard(find.widgetWithText(TextField, 'you@email.com'));
      final sent = tester.testTextInput.setClientArgs!;
      expect(sent['inputType']['name'], 'TextInputType.emailAddress');
      expect(sent['autofill']['hints'], [AutofillHints.email]);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('sign in fills in the code and waits for the tap', (tester) async {
    await start(tester, Routes.signIn);
    await tester.enterText(find.byType(TextField), 'zara@example.com');
    await tester.tap(find.text('Send code →'));
    await rest(tester);

    links.openSignInCode('012345');
    await rest(tester);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    // Opening the link again doesn't sign in either.
    links.openSignInCode('012345');
    await rest(tester);
    expect(backend.calls, [('requestSignInCode', null)]);

    await tester.tap(find.text('Sign in →'));
    await rest(tester);
    expect(backend.calls.last, ('verifySignInCode', '012345'));
    expect(backend.calls, hasLength(2));

    // A typed code still signs in by itself.
    await tester.enterText(find.byType(EditableText), '678901');
    await rest(tester);
    expect(backend.calls.last, ('verifySignInCode', '678901'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the code step fits a small phone with the keyboard open', (tester) async {
    await start(tester, Routes.signIn);
    await tester.enterText(find.byType(TextField), 'zara@example.com');
    await tester.tap(find.text('Send code →'));
    await rest(tester);
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    tester.platformDispatcher.textScaleFactorTestValue = 0.5; // the wide test font
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await rest(tester);
    await tester.scrollUntilVisible(find.text('Sign in →'), 50,
        scrollable: find.byType(Scrollable).first);
    expect(tester.getBottomLeft(find.text('Sign in →')).dy, lessThan(407));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sign up fills in the code and waits for the tap', (tester) async {
    await start(tester, Routes.signUp);
    final ctrl = Get.find<SignUpController>();
    ctrl.emailController.text = 'zara@example.com';
    ctrl.step.value = 2;
    await rest(tester);

    links.openSignInCode('012345');
    await rest(tester);
    expect(ctrl.otpController.text, '012345');
    expect(ctrl.step2Valid, isTrue);
    expect(backend.calls, isEmpty);

    await tester.tap(find.text('Continue →'));
    await rest(tester);
    expect(backend.calls, [('verifySignInCode', '012345')]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('says what to do when no page is waiting for a code', (tester) async {
    await start(tester, Routes.signIn);
    links.openSignInCode('012345');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Enter your email here first'), findsOneWidget);
    expect(backend.calls, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  group('a copied code', () {
    String? copied;
    late int looks;

    setUp(() {
      looks = 0;
      copied = null;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.getData') return null;
        looks++;
        return copied == null ? null : {'text': copied};
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    });

    Future<void> toCodePage(WidgetTester tester) async {
      await start(tester, Routes.signIn);
      await tester.enterText(find.byType(TextField), 'zara@example.com');
      await tester.tap(find.text('Send code →'));
      await rest(tester);
    }

    Future<void> leaveAndReturn(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive, AppLifecycleState.hidden,
        AppLifecycleState.paused, AppLifecycleState.hidden,
        AppLifecycleState.inactive, AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await rest(tester);
    }

    String boxes(WidgetTester tester) => tester
        .widget<PasteCodeButton>(find.byType(PasteCodeButton)).controller.text;

    test('is six digits and nothing else', () {
      expect(PasteCodeButton.codeIn('012345'), '012345');
      expect(PasteCodeButton.codeIn(' 012 345\n'), '012345');
      for (final other in [null, '', '12345', '1234567', 'Code 012345', '٠١٢٣٤٥']) {
        expect(PasteCodeButton.codeIn(other), isNull, reason: other);
      }
    });

    testWidgets('signs in when the paste button is tapped', (tester) async {
      await toCodePage(tester);
      await tester.tap(find.text('Paste code'));
      await rest(tester);
      expect(find.textContaining('Copy the 6-digit code'), findsOneWidget);
      expect(backend.calls, hasLength(1));

      copied = '012345';
      await tester.pump(const Duration(seconds: 8));
      await rest(tester);
      await tester.tap(find.text('Paste code'));
      await rest(tester);
      expect(backend.calls.last, ('verifySignInCode', '012345'));
      expect(backend.calls, hasLength(2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('fills in on the way back and waits for the tap', (tester) async {
      await toCodePage(tester);
      copied = '012345';
      await leaveAndReturn(tester);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // Looking would make the iPhone ask for permission.
        expect(looks, 0);
        expect(boxes(tester), isEmpty);
      } else {
        expect(boxes(tester), '012345');
        expect(backend.calls, [('requestSignInCode', null)]);

        // Cleared by the player, so it isn't put back.
        await tester.enterText(find.byType(EditableText), '');
        await leaveAndReturn(tester);
        expect(boxes(tester), isEmpty);

        // Doesn't replace what they are typing.
        await tester.enterText(find.byType(EditableText), '67');
        copied = '111222';
        await leaveAndReturn(tester);
        expect(boxes(tester), '67');
        expect(backend.calls, hasLength(1));
      }
      await tester.pumpWidget(const SizedBox());
    }, variant: const TargetPlatformVariant(
        {TargetPlatform.android, TargetPlatform.iOS}));

    testWidgets('goes into sign up, which waits for the tap', (tester) async {
      await start(tester, Routes.signUp);
      final ctrl = Get.find<SignUpController>();
      ctrl.emailController.text = 'zara@example.com';
      ctrl.step.value = 2;
      await rest(tester);
      copied = '012345';
      await tester.tap(find.text('Paste code'));
      await rest(tester);
      expect(ctrl.otpController.text, '012345');
      expect(backend.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
