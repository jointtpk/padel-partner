import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../open_alert.dart';
import 'alert_service.dart';
import 'backend_service.dart';
import 'identity_service.dart';
import 'safety_service.dart';

/// Push notifications on iPhone and Android. The server decides what to send
/// (functions/src/alerts.js); this tells it which phone the player uses, and
/// opens the right screen when one is tapped.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  static const _native = MethodChannel('padel_partner/notifications');
  static const _toneGap = Duration(seconds: 15); // a busy chat stays pleasant
  static const _staleKey = 'push_token_stale';

  /// False once the phone's settings are known to block notifications.
  final isAllowed = true.obs;

  String? _uid;
  String? _token;
  String? _registered; // what the server was last told
  AppLifecycleListener? _lifecycle;
  @visibleForTesting
  DateTime? lastTone;
  StreamSubscription<String>? _tokenSub;
  Worker? _blockedSub;

  FirebaseMessaging? get _messaging {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
    try {
      return FirebaseMessaging.instance;
    } catch (_) {
      return null; // Firebase isn't initialised
    }
  }

  /// Handles taps on notifications, including one that started the app.
  Future<void> init() async {
    final messaging = _messaging;
    if (messaging == null) return;
    try {
      FirebaseMessaging.onMessageOpenedApp.listen(_opened);
      await _dropStaleToken(messaging);
      final first = await messaging.getInitialMessage();
      if (first == null) return;
      await WidgetsBinding.instance.endOfFrame; // the home screen comes first
      _opened(first);
    } catch (e) {
      debugPrint('PushService.init error: $e');
    }
  }

  void _opened(RemoteMessage message) {
    if (IdentityService.instance.cached == null) return;
    final id = message.data['alertId'] as String?;
    if (id != null) AlertService.instance.markRead([id]);
    openPush(message.data);
  }

  /// Asks for permission, once, and sends this phone's pushes to [uid]. Safe
  /// to call again for the same account.
  Future<void> start(String uid) async {
    final messaging = _messaging;
    if (messaging == null || _uid == uid) return;
    _uid = uid;
    // Permission can change in the phone's settings while the app is away.
    _lifecycle ??= AppLifecycleListener(onResume: _register);
    _tokenSub ??= messaging.onTokenRefresh.listen((_) => _register(),
        onError: (e) => debugPrint('PushService token error: $e'));
    _blockedSub ??= ever(SafetyService.instance.blocked, (_) => _register());
    try {
      await WidgetsBinding.instance.endOfFrame;
      await _dropStaleToken(messaging);
      await messaging.requestPermission();
    } catch (e) {
      debugPrint('PushService.start error: $e');
    }
    await _register();
  }

  Future<void> _register() async {
    final messaging = _messaging;
    final uid = _uid;
    if (messaging == null || uid == null) return;
    try {
      final status =
          (await messaging.getNotificationSettings()).authorizationStatus;
      isAllowed.value = status == AuthorizationStatus.authorized ||
          status == AuthorizationStatus.provisional;
      if (!isAllowed.value) return;
      // Apple's token can take a moment, and Firebase's needs it.
      for (var i = 0; Platform.isIOS && i < 10; i++) {
        if (await messaging.getAPNSToken() != null) break;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      final token = await messaging.getToken();
      if (token == null || _uid != uid) return;
      final blocked = SafetyService.instance.blocked.toList()..sort();
      final state = '$uid $token $blocked';
      if (state == _registered) return;
      _token = token;
      await BackendService.instance.call('registerDevice', {
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'tone': true, // this version has the app's own sound
        'blocked': blocked,
      });
      _registered = state;
    } catch (e) {
      debugPrint('PushService.register error: $e'); // tried again on resume
    }
  }

  /// Plays the notification sound for news inside the app, unless the player
  /// turned notifications off or it has only just played. The phone keeps it
  /// quiet in silent mode.
  Future<void> playTone() async {
    final now = DateTime.now();
    final last = lastTone;
    if (!isAllowed.value ||
        (last != null && now.difference(last).abs() < _toneGap)) {
      return;
    }
    lastTone = now;
    try {
      await _native.invokeMethod<void>('playTone');
    } catch (e) {
      debugPrint('PushService.playTone error: $e');
    }
  }

  /// Stops this phone's pushes. Has to run while still signed in.
  Future<void> stop() async {
    _uid = null;
    _registered = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _tokenSub?.cancel();
    _tokenSub = null;
    _blockedSub?.dispose();
    _blockedSub = null;
    final token = _token;
    _token = null;
    if (token == null) return;
    try {
      await BackendService.instance.call(
          'forgetDevice', {'token': token}, const Duration(seconds: 4));
    } on BackendException {
      // Offline. The token is dropped as soon as the app is used again, so
      // the next player on this phone doesn't get this one's messages.
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_staleKey, true);
    }
  }

  Future<void> _dropStaleToken(FirebaseMessaging messaging) async {
    final sp = await SharedPreferences.getInstance();
    if (sp.getBool(_staleKey) != true) return;
    await messaging.deleteToken();
    await sp.remove(_staleKey);
  }

  Future<void> openSettings() async {
    try {
      if (Platform.isIOS) {
        await launchUrl(Uri.parse('app-settings:'));
      } else {
        await _native.invokeMethod<void>('openSettings');
      }
    } catch (e) {
      debugPrint('PushService.openSettings error: $e');
    }
  }
}
