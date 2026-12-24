import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'app/app_pages.dart';
import 'app/controllers/app_controller.dart';
import 'app/routes.dart';
import 'core/mock_data.dart';
import 'core/services/auth_service.dart';
import 'core/services/billing_service.dart';
import 'core/services/deep_link_service.dart';
import 'core/services/local_emulators.dart';
import 'core/services/push_service.dart';
import 'core/services/safety_service.dart';
import 'core/services/state_storage.dart';
import 'core/services/user_storage.dart';
import 'core/theme/tokens.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Firebase ──────────────────────────────────────────────────────────────
  // Initialise on every platform that has options configured (Android + Web
  // today; iOS/macOS still throw `UnsupportedError`).
  try {
    await Firebase.initializeApp(options: firebaseOptions());
    await useLocalEmulatorsIfAsked();
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }

  // ── System UI ─────────────────────────────────────────────────────────────
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  await SafetyService.instance.load();

  // ── Restore the session ───────────────────────────────────────────────────
  // A saved profile only counts with a sign-in the server has verified.
  // Without one (signed out, reinstalled, or updated from a version that
  // didn't verify emails) the player enters a new code. Their profile stays
  // in UserStorage's registry and is picked up again after that.
  var saved = await UserStorage.load();
  final needsSignIn = saved != null;
  if (Firebase.apps.isNotEmpty &&
      (saved == null || AuthService.instance.uid == null)) {
    await AuthService.instance.signOut();
    await StateStorage.clearAll();
    await UserStorage.clear();
    saved = null;
  }
  if (saved != null) kMe = saved;

  // ── GetX global controllers ───────────────────────────────────────────────
  Get.put(AppController(), permanent: true);

  // ── Deep links (padelpartner://join?d=…) ──────────────────────────────────
  // Skip on web — app_links is mobile-only and has no purpose without an
  // installed app to receive the URL.
  if (!kIsWeb) {
    // Fire-and-forget: cold-start link is dispatched via Future.microtask so
    // it runs after the navigator mounts.
    DeepLinkService.instance.init();
  }

  // ── Billing (in-app purchases) ────────────────────────────────────────────
  // Subscribed at launch so pending purchases (e.g. resumed after a kill)
  // are still acknowledged and Pro is granted even if the upgrade sheet has
  // been dismissed.
  BillingService.instance.init();

  runApp(PadelPartnerApp(
    initialRoute: saved != null
        ? Routes.home
        : needsSignIn
            ? Routes.signIn
            : Routes.signUp,
  ));

  // Last, because a tapped notification opens a screen.
  PushService.instance.init();
}

class PadelPartnerApp extends StatelessWidget {
  const PadelPartnerApp({super.key, required this.initialRoute});
  final String initialRoute;

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Padel Partner',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      initialRoute: initialRoute,
      getPages: AppPages.routes,
      defaultTransition: Transition.cupertino,
      transitionDuration: const Duration(milliseconds: 300),
      // Light clock and battery on the dark headers. MaterialApp would
      // otherwise pick dark ones to match the light theme.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: child!,
      ),
    );
  }

  ThemeData _buildTheme() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.blue900,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: AppColors.paper,
      // Remove the default splash / highlight effects
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      // App bar
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      // Page transitions
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS:     CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
