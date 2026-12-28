import 'dart:async';
import 'dart:convert';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../models/game.dart';
import 'backend_service.dart';
import '../theme/tokens.dart';
import 'game_sync_service.dart';
import 'identity_service.dart';
import 'tournament_service.dart';
import '../messages.dart';
import '../navigation.dart';

/// Listens for incoming `padelpartner://join?…` deep links and routes the
/// user into the matching game's detail screen.
///
/// Two URL forms are supported:
///   1. Short:    `padelpartner://join?id=<gameId>`
///                Used when the game is published to Firestore; the recipient
///                fetches the live document by id.
///   2. Embedded: `padelpartner://join?d=<base64url game JSON>`
///                Fallback when Firestore isn't available (no project,
///                offline, rules block writes). Self-contained — the URL
///                itself carries the entire game payload.
///
/// Encoders should prefer the short form via [buildShareUrl] which probes
/// Firestore availability and falls back automatically.
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;

  static const _scheme = 'padelpartner';
  static const _joinHost = 'join';

  /// Firebase Hosting domain for shareable HTTPS join links. The browser
  /// page at `/g/<id>` (`public/g.html`) bounces into the custom scheme so
  /// the existing handler picks the link up. Once iOS Universal Links /
  /// Android App Links are configured for this domain, the OS will route
  /// taps directly into the app and `_handle` will see the HTTPS URI.
  static const _hostingDomain = 'padelpartner-74b7d.web.app';

  /// Begin listening for cold-start + runtime links. Safe to call once on app
  /// launch.
  Future<void> init() async {
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) _handle(initial);
    } catch (e) {
      debugPrint('DeepLinkService initial link error: $e');
    }
    _sub = _appLinks.uriLinkStream.listen(
      _handle,
      onError: (e) => debugPrint('DeepLinkService stream error: $e'),
    );
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }

  /// Game ids become part of a Firestore path, so anything that could point
  /// at a different document (such as a slash) is refused.
  @visibleForTesting
  static bool isValidGameId(String id) =>
      RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id);

  /// Largest embedded `?d=` payload accepted. Real ones are a few KB.
  static const _maxEmbeddedLength = 32 * 1024;

  /// The code in a sign-in email's link: `https://<hosting>/code.html#123456`,
  /// or `padelpartner://code?c=123456` from that page's button.
  @visibleForTesting
  static String? signInCode(Uri uri) {
    final String? code;
    if (uri.scheme == _scheme && uri.host == 'code') {
      code = uri.queryParameters['c'];
    } else if (uri.scheme == 'https' &&
        uri.host == _hostingDomain &&
        uri.path == '/code.html') {
      code = uri.fragment;
    } else {
      return null;
    }
    return code != null && RegExp(r'^\d{6}$').hasMatch(code) ? code : null;
  }

  final _codePages = <bool Function(String code)>[];

  /// [fill] gets the code from a sign-in email's link, and returns whether its
  /// page has no more need of it. It must not send the code to the server:
  /// anyone can make a link, so signing in stays the player's own tap.
  void addCodePage(bool Function(String code) fill) => _codePages.add(fill);
  void removeCodePage(bool Function(String code) fill) => _codePages.remove(fill);

  @visibleForTesting
  void openSignInCode(String code) {
    for (final fill in _codePages) {
      if (fill(code)) return;
    }
    if (IdentityService.instance.cached != null) return; // already signed in
    // After a frame, as the app may still be starting.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => showNote(
          message: 'Enter your email here first to get a new code.',
          duration: const Duration(seconds: 6)))
      ..ensureVisualUpdate();
  }

  void _handle(Uri uri) {
    // The iPhone build check looks for this. No code or id goes in the log.
    if (kDebugMode) debugPrint('DeepLinkService got ${uri.scheme}://${uri.host}');
    final code = signInCode(uri);
    if (code != null) {
      openSignInCode(code);
      return;
    }
    final tournament = tournamentLink(uri);
    if (tournament != null) {
      _openTournament(tournament);
      return;
    }
    // Custom scheme: padelpartner://join?id=… or ?d=…
    if (uri.scheme == _scheme && uri.host == _joinHost) {
      final id = uri.queryParameters['id'];
      final encoded = uri.queryParameters['d'];
      if (id != null && id.isNotEmpty) {
        _handleByIdLookup(id);
      } else if (encoded != null && encoded.isNotEmpty) {
        _handleEmbedded(encoded);
      }
      return;
    }
    // HTTPS App / Universal Link: https://<hosting>/g/<gameId>
    if ((uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host == _hostingDomain &&
        uri.pathSegments.length >= 2 &&
        uri.pathSegments.first == 'g') {
      final id = uri.pathSegments[1];
      if (id.isNotEmpty) _handleByIdLookup(id);
    }
  }

  /// Opens the game with this id, or says that it's gone.
  Future<void> openGame(String gameId) => _handleByIdLookup(gameId);

  Future<void> _handleByIdLookup(String gameId) =>
      onlyOnce('open $gameId', () => _lookUp(gameId));

  Future<void> _lookUp(String gameId) async {
    if (!isValidGameId(gameId)) return;
    if (IdentityService.instance.cached == null) {
      _pendingGameId = gameId; // games are only visible once signed in
      return;
    }
    final game = await GameSyncService.instance
        .fetchGame(gameId)
        // Firestore waits forever when offline.
        .timeout(const Duration(seconds: 10), onTimeout: () => null);
    if (game == null) {
      debugPrint('DeepLinkService: no Firestore game for id=$gameId');
      showMessage(
        "Couldn't open that game",
        'The host may have cancelled it. Check your connection and try the link again.',
        backgroundColor: AppColors.ink,
        colorText: Colors.white,
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 5),
      );
      return;
    }
    _navigate(game);
  }

  /// The tournament a link points at, with the invite code if it carries one:
  /// `padelpartner://tournament?id=…&code=…` or `https://<hosting>/t/<id>?code=…`.
  @visibleForTesting
  static ({String id, String? code})? tournamentLink(Uri uri) {
    final String? id;
    if (uri.scheme == _scheme && uri.host == 'tournament') {
      id = uri.queryParameters['id'];
    } else if (uri.scheme == 'https' &&
        uri.host == _hostingDomain &&
        uri.pathSegments.length >= 2 &&
        uri.pathSegments.first == 't') {
      id = uri.pathSegments[1];
    } else {
      return null;
    }
    if (id == null || !isValidGameId(id)) return null;
    return (id: id, code: uri.queryParameters['code']);
  }

  /// With [code], whoever opens the link counts as invited.
  static String tournamentUrl(String id, {String? code}) =>
      'https://$_hostingDomain/t/$id${code == null ? '' : '?code=$code'}';

  Future<void> _openTournament(({String id, String? code}) link) async {
    if (IdentityService.instance.cached == null) {
      _pendingTournament = link;
      return;
    }
    if (link.code != null) {
      try {
        await TournamentService.instance.useCode(link.code!);
      } on BackendException catch (e) {
        // Still worth opening: anyone with the link may watch.
        debugPrint('DeepLinkService: invite code refused: ${e.message}');
      }
    }
    Future.microtask(() => Get.toNamed(Routes.tournament,
        arguments: link.id, preventDuplicates: false));
  }

  ({String id, String? code})? _pendingTournament;

  String? _pendingGameId;

  /// Opens a link that arrived before the player had signed in.
  void openPending() {
    final id = _pendingGameId;
    _pendingGameId = null;
    if (id != null) _handleByIdLookup(id);
    final tournament = _pendingTournament;
    _pendingTournament = null;
    if (tournament != null) _openTournament(tournament);
  }

  void _handleEmbedded(String encoded) {
    final game = decodeEmbedded(encoded);
    if (game != null) _navigate(game);
  }

  /// Decodes an embedded game, or returns null if the payload is oversized,
  /// malformed or has an unsafe id. Links can come from anyone.
  @visibleForTesting
  static Game? decodeEmbedded(String encoded) {
    if (encoded.length > _maxEmbeddedLength) return null;
    try {
      final jsonStr = utf8.decode(base64Url.decode(_padBase64(encoded)));
      final game = Game.fromMap(jsonDecode(jsonStr) as Map<String, dynamic>);
      return isValidGameId(game.id) ? game : null;
    } catch (e) {
      debugPrint('DeepLinkService failed to decode embedded link: $e');
      return null;
    }
  }

  void _navigate(Game game) {
    // Microtask so the navigator is mounted on cold start.
    Future.microtask(() {
      final open = Get.arguments;
      final isOpen = Get.currentRoute == Routes.detail &&
          open is Game &&
          open.id == game.id;
      // Another game's page may be open, and this one still has to show.
      if (!isOpen) {
        Get.toNamed(Routes.detail, arguments: game, preventDuplicates: false);
      }
    });
  }

  static String _padBase64(String s) {
    final mod = s.length % 4;
    if (mod == 0) return s;
    return s + '=' * (4 - mod);
  }

  /// Builds the shareable join URL for [game]. Order of preference:
  ///   1. HTTPS link (`https://<hosting>/g/<id>`) — clickable in any chat
  ///      app. Used when the game was successfully published to Firestore.
  ///   2. Custom-scheme link with embedded payload (`padelpartner://…?d=…`)
  ///      as a fallback when Firestore is unavailable.
  ///
  /// Hosting goes through the server, so a game is normally published already.
  /// Pass [isHost] false when sharing someone else's game, which came from
  /// Firestore in the first place.
  static Future<String> buildShareUrl(Game game, {required bool isHost}) async {
    final link = 'https://$_hostingDomain/g/${Uri.encodeComponent(game.id)}';
    if (!isHost) return link;
    const wait = Duration(seconds: 6); // Firestore waits forever when offline
    final published = await GameSyncService.instance
        .fetchGame(game.id)
        .timeout(wait, onTimeout: () => null);
    return published != null ? link : _buildEmbeddedUrl(game);
  }

  /// Synchronous embedded-payload fallback. Useful when callers can't await
  /// (or want to avoid the Firestore round-trip).
  static String buildShareUrlSync(Game game) => _buildEmbeddedUrl(game);

  static String _buildEmbeddedUrl(Game game) {
    final json = jsonEncode(game.toMap());
    final encoded = base64Url.encode(utf8.encode(json)).replaceAll('=', '');
    return '$_scheme://$_joinHost?d=$encoded';
  }
}
