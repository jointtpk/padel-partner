import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/models/booking.dart';
import '../../core/models/friend.dart';
import '../../core/models/game.dart';
import '../../core/models/line_up.dart';
import '../../core/models/player.dart';
import '../../core/models/tournament.dart';
import '../../core/mock_data.dart';
import '../../core/open_alert.dart';
import '../../core/services/alert_service.dart';
import '../../core/services/photo_service.dart';
import '../../core/services/plan_service.dart';
import '../../core/services/push_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/backend_service.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/game_sync_service.dart';
import '../../core/services/identity_service.dart';
import '../../core/services/safety_service.dart';
import '../../core/services/state_storage.dart';
import '../../core/services/tournament_service.dart';
import '../../core/services/user_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/alert_banner.dart';
import '../../core/widgets/plan_limit_sheet.dart';
import '../routes.dart';
import '../../core/messages.dart';

class AppController extends GetxController {
  static AppController get to => Get.find();

  final currentUser  = Rx<Player>(kMe);
  final bookings     = <Booking>[].obs;
  final friends      = <FriendEntry>[].obs;
  final requests     = <String, List<JoinRequest>>{}.obs;
  final gameChats    = <String, List<ChatMessage>>{}.obs;
  final friendChats  = <String, List<ChatMessage>>{}.obs;
  final hostedGames  = <Game>[].obs;

  /// The ones whose chat I'm in, because I organise or play them.
  final tournaments     = <Tournament>[].obs;
  final tournamentChats = <String, List<ChatMessage>>{}.obs;
  /// The signed-in account's plan, worked out by [PlanService].
  final subscription = PlanService.instance.plan;

  /// Live feed of all games published to Firestore (from any device).
  /// Used by home's "Open courts" and the browse screen so games hosted
  /// elsewhere are discoverable. Empty when Firestore is unavailable.
  final remoteGames = <Game>[].obs;
  StreamSubscription<List<Game>>? _remoteGamesSub;
  StreamSubscription<int>? _gamesPlayedSub;

  /// Line-ups arranged on this device: gameId → { player id: place (0..3) }.
  /// Shown at once, while the change is on its way to everyone else.
  final courtPositions = <String, Map<String, int>>{}.obs;

  /// The newest version of [game], which may have changed since it was opened.
  Game latestGame(Game game) => gameById(game.id) ?? game;

  /// A game I host or anyone published, or null if it's gone or hasn't loaded.
  Game? gameById(String id) =>
      hostedGames.firstWhereOrNull((g) => g.id == id) ??
      remoteGames.firstWhereOrNull((g) => g.id == id);

  /// The player id on each place of [game]'s court, or null where it is open.
  List<String?> courtLineUp(Game game) => lineUpOf(
      game,
      courtPositions[game.id] ??
          remoteGames.firstWhereOrNull((g) => g.id == game.id)?.positions);

  /// Moves a player to [slot], swapping with whoever is there, and shares the
  /// line-up with the other players. Only for the host.
  Future<void> setCourtPosition(Game game, String playerId, int slot) async {
    final positions = movedInLineUp(courtLineUp(game), playerId, slot);
    courtPositions[game.id] = positions;
    if (!await GameSyncService.instance.savePositions(game.id, positions)) {
      _toast("Couldn't save the line-up",
          "Other players won't see this change. Please try again.");
    }
  }

  void updateCurrentUser({
    String? name,
    String? handle,
    String? email,
    String? bio,
    String? city,
    int? age,
    String? gender,
    Map<String, String>? tags,
  }) {
    final cur = currentUser.value;
    final newName = name ?? cur.name;
    final next = cur.copyWith(
      name: newName,
      handle: handle ?? cur.handle,
      email: email ?? cur.email,
      bio: bio ?? cur.bio,
      city: city ?? cur.city,
      age: age ?? cur.age,
      gender: gender ?? cur.gender,
      tags: tags ?? cur.tags,
      initials: initialsOf(newName),
    );
    currentUser.value = next;
    kMe = next; // keep top-level kMe in sync for legacy non-reactive reads
    UserStorage.save(next);
    GameSyncService.instance.saveProfile(next);
    final myUid = IdentityService.instance.cached;
    if (myUid != null) {
      GameSyncService.instance.updateFriendSnapshots(
          myUid, next, friends.map((f) => f.userId).toList());
    }
  }

  /// Opens the app as [profile] once the server has verified their email.
  /// Returns false, changing nothing, if the profile couldn't be saved.
  Future<bool> startSession(Player profile) async {
    if (!await GameSyncService.instance.saveProfile(profile)) return false;
    await UserStorage.save(profile);
    kMe = profile;
    currentUser.value = profile;
    _startFriendReads();
    bootstrapPerAccountStreams();
    await _restoreGames();
    Get.offAllNamed(Routes.home);
    DeepLinkService.instance.openPending();
    return true;
  }

  /// Brings back the games this account hosts or plays in, for example after
  /// signing in on a new phone.
  Future<void> _restoreGames() async {
    final myUid = IdentityService.instance.cached;
    for (final g in await GameSyncService.instance.fetchAllGames()) {
      if (bookings.any((b) => b.gameId == g.id)) continue;
      if (g.hostUid == myUid) {
        hostedGames.add(g);
        bookings.add(Booking(gameId: g.id, status: 'hosting'));
      } else if (g.playerIds.contains(myUid)) {
        bookings.add(Booking(gameId: g.id, status: 'confirmed'));
      }
    }
  }

  /// Clears all local user state and returns to the sign-up screen.
  Future<void> signOut() async {
    await UserStorage.clear();
    await StateStorage.clearAll();
    // Tear down per-account subscriptions so the next account's
    // streams don't merge with the previous one's data.
    await PlanService.instance.stop();
    await _friendsSub?.cancel();
    _friendsSub = null;
    await _remoteGamesSub?.cancel();
    _remoteGamesSub = null;
    await _gamesPlayedSub?.cancel();
    _gamesPlayedSub = null;
    remoteGames.clear();
    for (final s in _gameChatSubs.values) {
      await s.cancel();
    }
    _gameChatSubs.clear();
    for (final s in _dmChatSubs.values) {
      await s.cancel();
    }
    _dmChatSubs.clear();
    _stopTournamentChats();
    _openChats.clear();
    bookings.clear();
    friends.clear();
    friendsLoaded.value = false;
    requests.clear();
    gameChats.clear();
    _readGameChats.clear();
    friendChats.clear();
    hostedGames.clear();
    courtPositions.clear();
    PhotoService.instance.clear();
    AlertService.instance.stop();
    await PushService.instance.stop();
    // Last, so nothing above is still listening without a sign-in.
    await AuthService.instance.signOut();
    currentUser.value = const Player(
      id: 'me',
      name: 'You',
      handle: '@you',
      level: 1.0,
      tier: 'rookie',
      badge: 'Rookie',
      avatarColor: Color(0xFFD5C7FF),
      initials: 'YO',
      city: '',
      wins: 0,
      games: 0,
      age: 0,
      gender: 'M',
    );
    kMe = currentUser.value;
    Get.offAllNamed(Routes.signUp);
  }

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '??';
    if (parts.length == 1) return parts[0].substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  // Match phase for demo: 'upcoming' | 'reminder_30' | 'reminder_15' | 'finished'
  final matchPhase = 'upcoming'.obs;

  /// Active Firestore listeners for hosted games' join requests, keyed by
  /// gameId. Cleaned up if the game is ever removed.
  final _requestSubs = <String, StreamSubscription>{};

  /// Active Firestore listeners for *my* pending bookings (joiner side).
  /// Keyed by gameId; cancelled once the booking leaves the 'pending' state.
  final _bookingSubs = <String, StreamSubscription>{};

  @override
  void onInit() {
    super.onInit();
    bookings.addAll(kInitialBookings);
    friends.addAll(kInitialFriends);
    requests.addAll(kInitialRequests);
    gameChats.addAll(kInitialGameChats);
    friendChats.addAll(kInitialFriendChats);
    // Restore persisted gameplay state (hosted games, bookings) before
    // wiring listeners so the watchers fire once with the rehydrated set
    // and (re-)attach Firestore listeners for them.
    _hydrate();
    // Host side: listen for incoming requests on each hosted game.
    ever<List<Game>>(hostedGames, _syncRequestSubs);
    // Joiner side: listen for the host's approve/decline on each pending
    // booking the user has submitted.
    ever<List<Booking>>(bookings, _syncBookingSubs);
    // Persist on every change so we never lose state if the app is killed.
    ever<List<Game>>(hostedGames, (g) => StateStorage.saveHostedGames(g));
    ever<List<Booking>>(bookings, (b) => StateStorage.saveBookings(b));
    // Auto-subscribe to chat for every hosted game and every confirmed
    // booking so the inbox unread badge stays accurate even before the
    // user opens the chat screen.
    ever<List<Game>>(hostedGames, (games) {
      for (final g in games) _ensureGameChatSub(g.id);
    });
    ever<List<Booking>>(bookings, (bs) {
      for (final b in bs) {
        if (b.status == 'confirmed' || b.status == 'hosting') {
          _ensureGameChatSub(b.gameId);
        }
      }
    });
    ever<List<FriendEntry>>(friends, (entries) {
      for (final f in entries) {
        if (f.status == 'friends') _ensureDmChatSub(f.userId);
      }
    });
    // Mirror Pro subscription state onto the current user's player profile
    // so the gold verified tick is reflected wherever Player is rendered
    // (own profile, host card, request rows on other devices via the
    // playerSnapshot).
    ever<Subscription>(subscription, _syncProBadge);
    // Apply the initial value too in case sub starts as Pro (e.g. restored).
    _syncProBadge(subscription.value);
    // Plan, friends and games. Does nothing until someone is signed in;
    // startSession calls it again after that.
    bootstrapPerAccountStreams();
  }

  /// Live Firestore games feed (shared by home + browse).
  void _ensureGamesSub() {
    if (_remoteGamesSub != null) return;
    _remoteGamesSub = GameSyncService.instance.streamAllGames().listen((games) {
      // Register any joiner snapshots embedded in remote games so the
      // line-up picker / court diagram can resolve them by uid on every
      // device — not just the host's.
      for (final g in games) {
        for (final entry in g.playerSnapshots.entries) {
          registerRemotePlayer(entry.value.copyWith(id: entry.key));
        }
        if (g.hostSnapshot != null && g.hostUid != null) {
          registerRemotePlayer(g.hostSnapshot!.copyWith(id: g.hostUid!));
        }
      }
      remoteGames.assignAll(_withoutBlockedHosts(games));
      syncHostedLineUps(games);
    });
  }

  /// Brings the players in my hosted games up to date with [games] from the
  /// server, because with auto-approve they join without this phone.
  @visibleForTesting
  void syncHostedLineUps(List<Game> games) {
    for (final latest in games) {
      final i = hostedGames.indexWhere((g) => g.id == latest.id);
      if (i < 0) continue;
      final mine = hostedGames[i];
      if (mine.spots == latest.spots &&
          mine.total == latest.total &&
          listEquals(mine.playerIds, latest.playerIds)) {
        continue;
      }
      // Whoever accepted an invite has a place, which this device doesn't know.
      courtPositions.remove(latest.id);
      hostedGames[i] = mine.copyWith(
        spots: latest.spots,
        total: latest.total,
        playerIds: latest.playerIds,
        playerSnapshots: latest.playerSnapshots,
      );
    }
  }

  void _syncProBadge(Subscription sub) {
    if (sub.plan == 'loading') return;
    final isPro = sub.plan == 'pro';
    if (currentUser.value.isPro == isPro) return;
    final next = currentUser.value.copyWith(isPro: isPro);
    currentUser.value = next;
    kMe = next;
    UserStorage.save(next);
  }

  void _setGamesPlayed(int games) {
    if (currentUser.value.games == games) return;
    final next = currentUser.value.copyWith(games: games);
    currentUser.value = next;
    kMe = next;
    UserStorage.save(next);
  }

  Future<void> _hydrate() async {
    // First, so chats that were already read never show as unread.
    final read = await StateStorage.loadReadGameChats();
    for (final entry in read.entries) {
      if (entry.value > (_readGameChats[entry.key] ?? 0)) {
        _readGameChats[entry.key] = entry.value;
      }
    }
    _startFriendReads();
    final games = await StateStorage.loadHostedGames();
    if (games.isNotEmpty) {
      hostedGames.addAll(games);
      // Re-register persisted joiner snapshots into kRemotePlayers so the
      // line-up picker / court diagram can resolve them by uid even
      // before the Firestore stream reconnects.
      for (final g in games) {
        for (final entry in g.playerSnapshots.entries) {
          registerRemotePlayer(entry.value.copyWith(id: entry.key));
        }
      }
      // The live games may have arrived first.
      syncHostedLineUps(remoteGames);
    }
    final saved = await StateStorage.loadBookings();
    if (saved.isNotEmpty) {
      // Avoid duplicating any bookings already loaded from kInitialBookings.
      final knownIds = bookings.map((b) => b.gameId).toSet();
      bookings.addAll(saved.where((b) => !knownIds.contains(b.gameId)));
    }
  }

  /// Adds/removes Firestore request listeners to match the current
  /// `hostedGames` set. Idempotent — safe to call as often as the list emits.
  void _syncRequestSubs(List<Game> games) {
    final wantIds = games.map((g) => g.id).toSet();
    // Cancel listeners for games no longer hosted.
    final stale = _requestSubs.keys.where((id) => !wantIds.contains(id)).toList();
    for (final id in stale) {
      _requestSubs.remove(id)?.cancel();
    }
    // Add listeners for newly-added games.
    for (final id in wantIds) {
      if (_requestSubs.containsKey(id)) continue;
      _requestSubs[id] = GameSyncService.instance
          .streamRequestsForGame(id)
          .listen(
            (remote) => _onRemoteRequestsChanged(id, remote),
            onError: (e) => debugPrint('AppController request listener error: $e'),
          );
    }
  }

  /// Adds/removes Firestore listeners for the joiner's own request status,
  /// one per *pending* booking. Once a booking flips to 'confirmed' (or is
  /// removed), the listener is torn down — the watcher fires again on the
  /// resulting `bookings` change and prunes accordingly.
  void _syncBookingSubs(List<Booking> all) {
    final wantIds = all
        .where((b) => b.status == 'pending')
        .map((b) => b.gameId)
        .toSet();
    final stale = _bookingSubs.keys.where((id) => !wantIds.contains(id)).toList();
    for (final id in stale) {
      _bookingSubs.remove(id)?.cancel();
    }
    for (final id in wantIds) {
      if (_bookingSubs.containsKey(id)) continue;
      _bookingSubs[id] = GameSyncService.instance
          .streamMyRequestStatus(id)
          .listen(
            (status) => _onMyRequestStatusChanged(id, status),
            onError: (e) => debugPrint('AppController booking listener error: $e'),
          );
    }
  }

  /// React to the host's decision on this device's join request. The player
  /// hears about it from [AlertService].
  void _onMyRequestStatusChanged(String gameId, String? status) {
    if (status == 'approved') {
      final idx = bookings.indexWhere((b) => b.gameId == gameId);
      if (idx >= 0 && bookings[idx].status == 'pending') {
        bookings[idx] = bookings[idx].copyWith(status: 'confirmed');
      }
    } else if (status == 'declined') {
      final idx = bookings.indexWhere((b) => b.gameId == gameId);
      if (idx >= 0 && bookings[idx].status == 'pending') {
        bookings.removeAt(idx);
        PlanService.instance.forgetJoin(gameId);
      }
    }
  }

  void _toast(String title, String body) {
    showMessage(
      '',
      '',
      titleText: Text(title, style: AppFonts.display(14, color: AppColors.ink)),
      messageText: Text(body,
          style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
      backgroundColor: AppColors.ball,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    );
  }

  /// Merge Firestore-side join requests into the local `requests` map.
  /// Existing local-only entries (other test users) are preserved by keying
  /// on userId.
  void _onRemoteRequestsChanged(String gameId, List<RemoteJoinRequest> all) {
    final remote = all
        .where((r) => !SafetyService.instance.isBlocked(r.userId))
        .toList();
    // Cache requester profiles keyed by their cross-device userId so
    // `playerById(uid)` resolves them. The snapshot's own `id` is `'me'`
    // (the joiner's local kMe.id) and would collide with the host's own
    // kMe — so we re-stamp it with the requester's uid before registering.
    for (final r in remote) {
      final p = r.playerSnapshot;
      if (p != null) registerRemotePlayer(p.copyWith(id: r.userId));
    }
    // Merge: keep any local entries that aren't in the remote set; replace
    // entries that are.
    final remoteIds = remote.map((r) => r.userId).toSet();
    final existing = requests[gameId] ?? const <JoinRequest>[];
    final localOnly = existing.where((r) => !remoteIds.contains(r.userId));
    final next = <JoinRequest>[
      ...localOnly,
      ...remote.map((r) => r.toLocal()),
    ];
    requests[gameId] = next;
    requests.refresh();
  }

  // ─── Safety ────────────────────────────────────────────────────────────────

  List<Game> _withoutBlockedHosts(List<Game> games) => games
      .where((g) => !SafetyService.instance.isBlocked(g.hostUid))
      .toList();

  /// Blocks [uid]: ends any friendship and hides their games, messages and
  /// requests on this device.
  Future<void> blockUser(String uid) async {
    await SafetyService.instance.block(uid, name: playerById(uid)?.name);
    removeFriend(uid);
    _dmChatSubs.remove(uid)?.cancel();
    friendChats.remove(uid);
    remoteGames.removeWhere((g) => g.hostUid == uid);
    for (final id in gameChats.keys.toList()) {
      gameChats[id] = gameChats[id]!.where((m) => m.from != uid).toList();
    }
    syncTournaments(
        tournaments.where((t) => t.organiserUid != uid).toList());
    for (final id in tournamentChats.keys.toList()) {
      tournamentChats[id] =
          tournamentChats[id]!.where((m) => m.from != uid).toList();
    }
    for (final id in requests.keys.toList()) {
      requests[id] = requests[id]!.where((r) => r.userId != uid).toList();
    }
  }

  Future<void> unblockUser(String uid) async {
    await SafetyService.instance.unblock(uid);
    // Re-subscribe so messages hidden while they were blocked come back.
    for (final s in _gameChatSubs.values) {
      s.cancel();
    }
    _gameChatSubs.clear();
    _stopTournamentChats();
    bootstrapPerAccountStreams();
    await refreshAll();
  }

  Future<bool> reportUser(String uid, String reason, {String? content}) async {
    final myUid = await IdentityService.instance.uid();
    if (myUid == null) return false;
    return GameSyncService.instance.reportUser(
      myUid: myUid, reportedUid: uid, reason: reason, content: content);
  }

  /// Permanently deletes the account's cloud data, then everything on this
  /// device. Returns false, leaving the account signed in, if the cloud
  /// deletion could not be completed.
  Future<bool> deleteAccount() async {
    try {
      await BackendService.instance
          .call('deleteAccount', {}, const Duration(minutes: 1));
    } on BackendException {
      return false;
    }
    final email = currentUser.value.email;
    await SafetyService.instance.clear();
    await signOut();
    if (email != null) await UserStorage.forget(email);
    return true;
  }

  // ─── Friends ───────────────────────────────────────────────────────────────
  String getFriendStatus(String uid) =>
      friends.firstWhereOrNull((f) => f.userId == uid)?.status ?? 'none';

  bool isFriend(String uid) => getFriendStatus(uid) == 'friends';

  /// True once the friend list has arrived, so that an empty one means that
  /// there are no friends.
  final friendsLoaded = false.obs;

  /// Players I am friends with, or with a request in the given [status].
  List<Player> friendPlayers(String status) => [
        for (final f in friends)
          if (f.status == status)
            playerById(f.userId) ?? unknownPlayer(f.userId),
      ];

  /// Asks [uid] to be friends, or accepts them if they asked first.
  Future<void> addFriend(String uid) async {
    final status = getFriendStatus(uid);
    if (status == 'pending_in') return approveFriend(uid);
    if (status != 'none') return;
    friends.add(FriendEntry(userId: uid, status: 'pending_out'));
    if (await _pushFriendRequest(uid)) return;
    await _refreshFriends();
    // Refused because they asked me at the same moment: we both want it.
    if (getFriendStatus(uid) == 'pending_in') return approveFriend(uid);
    if (isFriend(uid)) return;
    friends.removeWhere((f) => f.userId == uid);
    _toast("Couldn't send the friend request", 'Please try again.');
  }

  Future<void> approveFriend(String uid) async {
    final i = friends.indexWhere((f) => f.userId == uid);
    if (i >= 0) friends[i] = friends[i].copyWith(status: 'friends');
    if (await _pushFriendAccept(uid)) return;
    await _refreshFriends();
    if (isFriend(uid)) return;
    _toast("Couldn't accept the request",
        getFriendStatus(uid) == 'none' ? 'It was cancelled.' : 'Please try again.');
  }

  /// Ends a friendship, declines a request or cancels one I sent.
  Future<void> removeFriend(String uid) async {
    friends.removeWhere((f) => f.userId == uid);
    _dropOldFriendChats();
    final myUid = IdentityService.instance.cached;
    if (myUid == null ||
        await GameSyncService.instance
            .removeFriend(myUid: myUid, theirUid: uid)) {
      return;
    }
    await _refreshFriends();
    _toast("That didn't work", 'Please try again.');
  }

  /// Everyone but me in [game], by uid.
  Map<String, Player> _othersIn(Game game) {
    final mine = hostedGames.any((g) => g.id == game.id);
    final host = game.hostSnapshot;
    return {
      if (!mine && host != null && game.hostUid != null)
        game.hostUid!: host.copyWith(id: game.hostUid),
      for (final id in game.playerIds)
        if (game.playerSnapshots[id] ?? playerById(id) case final p?)
          id: p.copyWith(id: id),
    }..removeWhere((uid, _) =>
        uid == 'me' ||
        uid == IdentityService.instance.cached ||
        SafetyService.instance.isBlocked(uid));
  }

  /// Players in the games I host or have a place in, with that game.
  List<({Player player, Game game})> get partners => _playersIn({
        for (final g in [...hostedGames, ...remoteGames])
          if (hostedGames.any((h) => h.id == g.id) ||
              g.hostUid == IdentityService.instance.cached ||
              g.playerIds.contains(IdentityService.instance.cached))
            g.id: g,
      }.values);

  List<({Player player, Game game})> _playersIn(Iterable<Game> games) {
    final seen = <String>{};
    return [
      for (final g in games)
        for (final p in _othersIn(g).values)
          if (seen.add(p.id)) (player: p, game: g),
    ];
  }

  /// Players who aren't friends yet: first those in my games, then some from
  /// the newest other games.
  List<({Player player, Game game, bool together})> get suggestedFriends {
    final known = friends.map((f) => f.userId).toSet();
    final mine = partners;
    known.addAll(mine.map((s) => s.player.id));
    return [
      for (final s in mine)
        if (getFriendStatus(s.player.id) == 'none')
          (player: s.player, game: s.game, together: true),
      for (final s in _playersIn(remoteGames)
          .where((s) => !known.contains(s.player.id))
          .take(20))
        (player: s.player, game: s.game, together: false),
    ];
  }

  int get pendingFriendRequests =>
      friends.where((f) => f.status == 'pending_in').length;

  Future<bool> _pushFriendRequest(String theirUid) async {
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return true;
    return GameSyncService.instance.sendFriendRequest(
      myUid: myUid,
      mySnapshot: currentUser.value,
      theirUid: theirUid,
      theirSnapshot: kRemotePlayers[theirUid],
    );
  }

  Future<bool> _pushFriendAccept(String theirUid) async {
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return true;
    return GameSyncService.instance.acceptFriendRequest(
      myUid: myUid,
      mySnapshot: currentUser.value,
      theirUid: theirUid,
    );
  }

  /// Active subscription to my friend list in Firestore.
  StreamSubscription<List<RemoteFriendEntry>>? _friendsSub;

  /// Manual one-shot refresh of every cross-device data source —
  /// invoked by the pull-to-refresh gesture on Home / Browse so the
  /// user has a recovery action when a stream has stalled or hasn't
  /// caught up yet. Returns once all fetches have settled so the
  /// `RefreshIndicator` can dismiss its spinner.
  Future<void> refreshAll() async {
    PhotoService.instance.refresh();
    await Future.wait<void>([
      GameSyncService.instance.fetchAllGames().then((games) {
        if (games.isNotEmpty) {
          // Mirror the registration the streamAllGames listener does so
          // joiner snapshots / host snapshots are available immediately.
          for (final g in games) {
            for (final entry in g.playerSnapshots.entries) {
              registerRemotePlayer(entry.value.copyWith(id: entry.key));
            }
            if (g.hostSnapshot != null && g.hostUid != null) {
              registerRemotePlayer(g.hostSnapshot!.copyWith(id: g.hostUid!));
            }
          }
          remoteGames.assignAll(_withoutBlockedHosts(games));
          syncHostedLineUps(games);
        }
      }),
      // Friend list one-shot — the override UID may have just been
      // set, in which case the persistent stream isn't subscribed yet.
      _refreshFriends(),
    ]);
  }

  Future<void> _refreshFriends() async {
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return;
    final entries = await GameSyncService.instance.fetchMyFriends(myUid);
    if (entries != null) syncFriends(entries);
  }

  /// Re-subscribes to per-account streams after a fresh sign-in. The
  /// sign-out path tears them down so the new account starts clean —
  /// without this hook the friend list (and chat) would silently stay
  /// dark after sign-in until the next app launch.
  void bootstrapPerAccountStreams() {
    final uid = IdentityService.instance.cached;
    if (uid == null) return;
    PlanService.instance.start(uid);
    AlertService.instance.start(uid);
    PushService.instance.start(uid);
    _ensureGamesSub();
    _ensureFriendsSub();
    _ensureTournamentsSub();
    _gamesPlayedSub ??= GameSyncService.instance.watchGamesPlayed(uid).listen(
        _setGamesPlayed,
        onError: (e) => debugPrint('AppController games played error: $e'));
    for (final g in hostedGames) {
      _ensureGameChatSub(g.id);
    }
    for (final b in bookings) {
      if (b.status == 'confirmed' || b.status == 'hosting') {
        _ensureGameChatSub(b.gameId);
      }
    }
    for (final f in friends) {
      if (f.status == 'friends') _ensureDmChatSub(f.userId);
    }
  }

  /// Subscribes (idempotently) to `users/{myUid}/friends`. Called from
  /// `onInit` once the identity is resolved so friend requests sent
  /// from another device land in the local list automatically.
  void _ensureFriendsSub() {
    if (_friendsSub != null) return;
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return;
    _friendsSub = GameSyncService.instance
        .streamMyFriends(myUid)
        .listen(syncFriends,
            onError: (e) => debugPrint('AppController friends sub error: $e'));
  }

  /// Makes my friend list match the server's, which also has what this phone
  /// is still sending. Whoever isn't in it declined, or ended the friendship.
  @visibleForTesting
  void syncFriends(List<RemoteFriendEntry> entries) {
    final remote = entries
        .where((r) => !SafetyService.instance.isBlocked(r.otherUid))
        .toList();
    // Stash any embedded profile snapshots so `playerById(theirUid)`
    // resolves them in the friends UI.
    for (final r in remote) {
      final p = r.otherSnapshot;
      if (p != null) registerRemotePlayer(p.copyWith(id: r.otherUid));
    }
    friends.assignAll(
        remote.map((r) => FriendEntry(userId: r.otherUid, status: r.status)));
    friendsLoaded.value = true;
    _dropOldFriendChats();
  }

  /// Lets go of chats with players who are no longer friends, except the one
  /// on screen. Not on every change of [friends], which is briefly empty
  /// while it is replaced.
  void _dropOldFriendChats() {
    for (final uid in {..._dmChatSubs.keys, ...friendChats.keys}) {
      if (isFriend(uid) || uid == openChat) continue;
      _dmChatSubs.remove(uid)?.cancel();
      friendChats.remove(uid);
    }
  }

  // ─── Bookings ─────────────────────────────────────────────────────────────
  String getBookingStatus(String gameId) =>
      bookings.firstWhereOrNull((b) => b.gameId == gameId)?.status ?? 'none';

  /// Games that the server is being asked to let me into right now.
  final joining = <String>{}.obs;

  /// Asks to join [gameId]. Returns the booking's status, 'confirmed' or
  /// 'pending', or null, after telling the player why, if the server refused.
  /// Also null, without asking again, while an earlier request is on its way.
  Future<String?> requestJoin(String gameId) async {
    if (!joining.add(gameId)) return null;
    try {
      return await _requestJoin(gameId);
    } finally {
      joining.remove(gameId);
    }
  }

  Future<String?> _requestJoin(String gameId) async {
    final bool isIn;
    try {
      isIn = await GameSyncService.instance.requestJoin(gameId: gameId);
    } on BackendException catch (e) {
      _showRefusal(e);
      return null;
    }
    final status = isIn ? 'confirmed' : 'pending';
    PlanService.instance.record(LimitedAction.join, gameId);
    bookings.removeWhere((b) => b.gameId == gameId);
    bookings.add(Booking(gameId: gameId, status: status));
    return status;
  }

  // ─── Invites ──────────────────────────────────────────────────────────────
  /// Friends who haven't answered yet: my game's id → their uids.
  final invitedFriends = <String, Set<String>>{}.obs;

  /// Games I'm invited to and haven't answered. Known while they're on screen.
  final myInvites = <String>{}.obs;

  /// Follows the invites to [gameId] until the result is cancelled.
  StreamSubscription<void> followInvites(String gameId, {required bool asHost}) =>
      asHost
          ? GameSyncService.instance
              .streamInvited(gameId)
              .listen((uids) => invitedFriends[gameId] = uids)
          : GameSyncService.instance.streamMyRequestStatus(gameId).listen(
              (status) => status == 'invited'
                  ? myInvites.add(gameId)
                  : myInvites.remove(gameId));

  /// Invites a friend to place [slot] of my game. They're in once they accept.
  Future<void> inviteFriend(String gameId, String uid, int slot) =>
      _orRefusal(() => GameSyncService.instance.inviteToGame(gameId, uid, slot));

  Future<void> takeBackInvite(String gameId, String uid) =>
      _orRefusal(() => GameSyncService.instance.endInvite(gameId, friendUid: uid));

  Future<void> declineInvite(String gameId) =>
      _orRefusal(() => GameSyncService.instance.endInvite(gameId));

  Future<void> _orRefusal(Future<void> Function() ask) async {
    try {
      await ask();
    } on BackendException catch (e) {
      _showRefusal(e);
    }
  }

  void _showRefusal(BackendException e) {
    final action = e.reason == 'free_limit'
        ? LimitedAction.values.firstWhereOrNull((a) => a.name == e.limit)
        : null;
    if (action != null) {
      showPlanLimitSheet(action);
    } else {
      _toast("That didn't work", e.message);
    }
  }

  // ─── Requests ─────────────────────────────────────────────────────────────
  int get totalPendingRequests =>
      requests.values.fold(0, (sum, list) => sum + list.length);

  void approveJoin(String gameId, String uid) {
    final gi = hostedGames.indexWhere((g) => g.id == gameId);
    if (gi >= 0 && hostedGames[gi].spots <= 0) {
      _toast('Game is full', 'Free up a spot before approving anyone else.');
      return;
    }
    requests[gameId] = (requests[gameId] ?? [])
        .where((r) => r.userId != uid)
        .toList();
    requests.refresh();
    // Mark booking confirmed for the user (in a real app, update Firestore)
    final idx = bookings.indexWhere((b) => b.gameId == gameId);
    if (idx >= 0) bookings[idx] = bookings[idx].copyWith(status: 'confirmed');
    // Add the approved joiner to the game's playerIds + decrement spots so
    // both the host's own UI and any remote viewer's UI see the player
    // appear in the line-up. Republishes the game so Firestore picks up
    // the change for cross-device sync.
    if (gi >= 0) {
      final g = hostedGames[gi];
      if (!g.playerIds.contains(uid)) {
        // Stamp the joiner's snapshot onto the game so the line-up
        // survives an app restart. kRemotePlayers is in-memory; without
        // this, the host would lose the joiner's name/avatar after a
        // relaunch even though their uid is still in playerIds.
        final snapshot = kRemotePlayers[uid];
        final mergedSnapshots = Map<String, Player>.from(g.playerSnapshots);
        if (snapshot != null) mergedSnapshots[uid] = snapshot;
        final next = g.copyWith(
          playerIds: [...g.playerIds, uid],
          spots: (g.spots - 1).clamp(0, g.total),
          playerSnapshots: mergedSnapshots,
          hostSnapshot: currentUser.value,
        );
        hostedGames[gi] = next;
        GameSyncService.instance.approveRequest(next, uid);
        return;
      }
    }
    // Already in the line-up, so only the request needs an answer.
    GameSyncService.instance.updateRequestStatus(
      gameId: gameId,
      requesterUid: uid,
      status: 'approved',
    );
  }

  void declineJoin(String gameId, String uid) {
    requests[gameId] = (requests[gameId] ?? [])
        .where((r) => r.userId != uid)
        .toList();
    requests.refresh();
    GameSyncService.instance.updateRequestStatus(
      gameId: gameId,
      requesterUid: uid,
      status: 'declined',
    );
  }

  // ─── Chat ─────────────────────────────────────────────────────────────────

  /// Active Firestore listeners for cross-device chat threads, keyed by
  /// the local map key (gameId for game chats, friend uid for DMs).
  final _gameChatSubs = <String, StreamSubscription>{};
  final _dmChatSubs = <String, StreamSubscription>{};

  /// The game or player whose chat is on screen.
  String? openChat;

  /// How far each chat has been read on this device: gameId, or 'dm:' and the
  /// friend's uid → `sentAt` of the newest message seen.
  final _readGameChats = <String, int>{}.obs;

  /// Messages from other players, in any game chat, that haven't been seen.
  int get unreadGameMessages {
    return gameChats.keys.fold(0, (sum, id) => sum + unreadInGame(id));
  }

  /// Under this key in [_readGameChats]: when this device started counting
  /// unread direct messages. Older ones were never counted, so they are not
  /// suddenly new.
  static const _friendReadsSince = 'dm';

  void _startFriendReads() => _readGameChats.putIfAbsent(_friendReadsSince, () {
        final now = DateTime.now().microsecondsSinceEpoch;
        StateStorage.saveReadGameChats(
            {..._readGameChats, _friendReadsSince: now});
        return now;
      });

  int unreadInGame(String gameId) =>
      _unread(gameChats[gameId], _readGameChats[gameId] ?? 0);

  int unreadFromFriend(String uid) {
    final since = _readGameChats[_friendReadsSince];
    return since == null
        ? 0
        : _unread(friendChats[uid], _readGameChats['dm:$uid'] ?? since);
  }

  static int _unread(List<ChatMessage>? chat, int readUpTo) =>
      (chat ?? const [])
          .where((m) => m.from != 'me' && m.sentAt > readUpTo)
          .length;

  int unreadInTournament(String id) =>
      _unread(tournamentChats[id], _readGameChats[id] ?? 0);

  /// Everything unread in the inbox.
  int get unreadMessages => [
        unreadGameMessages,
        ...friendChats.keys.map(unreadFromFriend),
        ...tournamentChats.keys.map(unreadInTournament),
      ].fold(0, (sum, n) => sum + n);

  /// Records that everything now in [gameId]'s chat has been seen.
  void markGameChatRead(String gameId) =>
      _markRead(gameId, gameChats[gameId]);

  void markFriendChatRead(String uid) => _markRead('dm:$uid', friendChats[uid]);

  void markTournamentChatRead(String id) => _markRead(id, tournamentChats[id]);

  void _markRead(String key, List<ChatMessage>? chat) {
    final readUpTo = _readGameChats[key] ?? 0;
    final newest = (chat ?? const <ChatMessage>[])
        .fold(readUpTo, (at, m) => m.sentAt > at ? m.sentAt : at);
    if (newest == readUpTo) return;
    _readGameChats[key] = newest;
    StateStorage.saveReadGameChats(Map.of(_readGameChats));
  }

  void sendGameMessage(String gameId, String text) {
    final msg = ChatMessage(from: 'me', text: text, t: _nowTime());
    final list = List<ChatMessage>.from(gameChats[gameId] ?? []);
    list.add(msg);
    gameChats[gameId] = list;
    gameChats.refresh();
    final myUid = IdentityService.instance.cached;
    if (myUid != null) {
      GameSyncService.instance.sendGameMessage(
        gameId: gameId,
        message: msg,
        fromUid: myUid,
      );
    }
    _ensureGameChatSub(gameId);
  }

  /// Whether messaging [uid] would open a new chat. False until the thread
  /// has loaded, so an existing chat is never mistaken for a new one.
  bool isNewFriendChat(String uid) => friendChats[uid]?.isEmpty ?? false;

  /// Direct chats the server has confirmed exist.
  final _openChats = <String>{};

  Future<void> sendFriendMessage(String uid, String text) async {
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return;
    final isNew = isNewFriendChat(uid);
    final msg = ChatMessage(from: 'me', text: text, t: _nowTime());
    friendChats[uid] = [...?friendChats[uid], msg];
    if (!_openChats.contains(uid)) {
      try {
        await GameSyncService.instance.startChat(uid);
      } on BackendException catch (e) {
        friendChats[uid] =
            friendChats[uid]!.where((m) => !identical(m, msg)).toList();
        _showRefusal(e);
        return;
      }
      _openChats.add(uid);
      if (isNew) PlanService.instance.record(LimitedAction.chat, uid);
    }
    _ensureDmChatSub(uid);
    if (!await GameSyncService.instance.sendDmMessage(
      conversationId: GameSyncService.dmConversationId(myUid, uid),
      message: msg,
      fromUid: myUid,
    )) {
      _toast("Your message wasn't sent", 'Please try again.');
    }
  }

  /// Subscribes to a game's chat thread once. Subsequent calls are
  /// no-ops. Replaces the local `gameChats[gameId]` with the server
  /// stream's authoritative ordering on each emission.
  void _ensureGameChatSub(String gameId) {
    if (_gameChatSubs.containsKey(gameId)) return;
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return;
    var loaded = false;
    _gameChatSubs[gameId] = GameSyncService.instance
        .streamGameMessages(gameId: gameId, myUid: myUid)
        .listen((msgs) {
      final before = loaded ? gameChats[gameId] : null;
      loaded = true;
      final now =
          msgs.where((m) => !SafetyService.instance.isBlocked(m.from)).toList();
      gameChats[gameId] = now;
      gameChats.refresh();
      final club = gameById(gameId)?.club ?? 'Game chat';
      showNewMessage(gameId, club, before, now,
          onTap: () => openGameChat(gameId, club),
          senderName: (uid) => playerById(uid)?.name);
    }, onError: (e) => debugPrint('AppController game chat sub error: $e'));
  }

  void _ensureDmChatSub(String friendUid) {
    if (_dmChatSubs.containsKey(friendUid)) return;
    final myUid = IdentityService.instance.cached;
    if (myUid == null) return;
    var loaded = false;
    final convoId = GameSyncService.dmConversationId(myUid, friendUid);
    _dmChatSubs[friendUid] = GameSyncService.instance
        .streamDmMessages(conversationId: convoId, myUid: myUid)
        .listen((msgs) {
      if (SafetyService.instance.isBlocked(friendUid)) return;
      final before = loaded ? friendChats[friendUid] : null;
      loaded = true;
      friendChats[friendUid] = msgs;
      friendChats.refresh();
      final name = playerById(friendUid)?.name ?? 'New message';
      showNewMessage(friendUid, name, before, msgs,
          onTap: () => openFriendChat(friendUid, name));
    }, onError: (e) => debugPrint('AppController dm chat sub error: $e'));
  }

  // Tournaments

  StreamSubscription<List<Tournament>>? _tournamentsSub;
  final _tournamentChatSubs = <String, StreamSubscription>{};
  final _askedForChat = <String>{};

  void _ensureTournamentsSub() {
    _tournamentsSub ??= TournamentService.instance.watchMine().listen(
        syncTournaments,
        onError: (e) => debugPrint('AppController tournaments error: $e'));
  }

  void _stopTournamentChats() {
    _tournamentsSub?.cancel();
    _tournamentsSub = null;
    syncTournaments(const []);
    _askedForChat.clear();
  }

  /// Follows the chats of [mine] that I'm in, and leaves all others.
  @visibleForTesting
  void syncTournaments(List<Tournament> mine) {
    final uid = TournamentService.instance.myUid;
    final now = DateTime.now();
    tournaments.assignAll(mine.where((t) => t.hasChatFor(uid)));
    final ids = {for (final t in tournaments) t.id};
    for (final id in _tournamentChatSubs.keys.toList()) {
      if (!ids.contains(id)) _tournamentChatSubs.remove(id)!.cancel();
    }
    tournamentChats.removeWhere((id, _) => !ids.contains(id));
    for (final t in tournaments) {
      // Older chats still load when they are opened.
      if (now.difference(DateTime.parse(t.details.endsOn)).inDays <= 30) {
        _ensureTournamentChatSub(t.id);
      }
    }
  }

  void _ensureTournamentChatSub(String id) {
    if (_tournamentChatSubs.containsKey(id)) return;
    final uid = TournamentService.instance.myUid;
    if (uid == null) return;
    Tournament? find() => tournaments.firstWhereOrNull((t) => t.id == id);
    final t = find();
    if (t != null && t.organiserUid != uid && t.playerUids == null) {
      // From before there were chats. Once the server has let the players in,
      // the tournament changes and this runs again.
      if (_askedForChat.add(id)) {
        TournamentService.instance.run('openChat', id).ignore();
      }
      return;
    }
    var loaded = false;
    _tournamentChatSubs[id] =
        TournamentService.instance.watchMessages(id).listen((all) {
      final before = loaded ? tournamentChats[id] : null;
      loaded = true;
      final now =
          all.where((m) => !SafetyService.instance.isBlocked(m.from)).toList();
      tournamentChats[id] = now;
      final name = find()?.details.name ?? 'Tournament chat';
      showNewMessage(id, name, before, now,
          onTap: () => openTournamentChat(id, name),
          senderName: (uid) => find()?.player(uid)?.name);
    }, onError: (e) {
      debugPrint('AppController tournament chat error: $e');
      _tournamentChatSubs.remove(id);
    });
  }

  Future<void> sendTournamentMessage(String id, String text) async {
    _ensureTournamentChatSub(id);
    try {
      await TournamentService.instance
          .sendMessage(id, ChatMessage(from: 'me', text: text, t: _nowTime()));
    } catch (e) {
      debugPrint('sendTournamentMessage error: $e');
      showMessage('Not sent', "Couldn't send your message. Please try again.");
    }
  }

  // Any kind of chat. [type] is 'game', 'friend' or 'tournament'.

  RxMap<String, List<ChatMessage>> chatsOf(String type) => switch (type) {
        'friend' => friendChats,
        'tournament' => tournamentChats,
        _ => gameChats,
      };

  void markChatRead(String type, String id) => switch (type) {
        'friend' => markFriendChatRead(id),
        'tournament' => markTournamentChatRead(id),
        _ => markGameChatRead(id),
      };

  /// Shows a banner if [now] has a message from someone else that wasn't there
  /// [before], unless that chat is on screen. Nothing is new when the chat has
  /// only just loaded, which is when [before] is null.
  @visibleForTesting
  void showNewMessage(String chatId, String title, List<ChatMessage>? before,
      List<ChatMessage> now,
      {required VoidCallback onTap, String? Function(String uid)? senderName}) {
    if (before == null || openChat == chatId) return;
    final seen = before.fold(0, (at, m) => m.sentAt > at ? m.sentAt : at);
    final m =
        now.where((m) => m.from != 'me' && m.sentAt > seen).lastOrNull;
    if (m == null ||
        !isRecent(DateTime.fromMicrosecondsSinceEpoch(m.sentAt))) {
      return;
    }
    final sender = senderName?.call(m.from);
    showAlertBanner(
        title, sender == null ? m.text : '$sender: ${m.text}', onTap);
  }

  /// Public helper for screens to bootstrap chat sync — `ChatScreen`
  /// calls this on open so it always pulls from Firestore even if the
  /// local copy is empty (e.g. fresh install).
  void ensureChatSubscribed(
      {String? gameId, String? friendUid, String? tournamentId}) {
    if (gameId != null) _ensureGameChatSub(gameId);
    if (friendUid != null) _ensureDmChatSub(friendUid);
    if (tournamentId != null) _ensureTournamentChatSub(tournamentId);
  }

  // ─── Host games ───────────────────────────────────────────────────────────
  /// Publishes [game]. Returns false, after telling the player why, if the
  /// server refused.
  Future<bool> addHostedGame(Game game) async {
    // Stamp the host's uid *and* a snapshot of their profile on the game so
    // other devices can render the "Hosted by" card. The server sets its own.
    final stamped = game.copyWith(
      hostUid: IdentityService.instance.cached,
      hostSnapshot: currentUser.value,
    );
    try {
      await GameSyncService.instance.createGame(stamped);
    } on BackendException catch (e) {
      _showRefusal(e);
      return false;
    }
    hostedGames.add(stamped);
    PlanService.instance.record(LimitedAction.host, stamped.id);
    bookings.add(Booking(gameId: stamped.id, status: 'hosting'));
    return true;
  }

  /// Removes a hosted game entirely: drops it from local state, deletes
  /// the matching booking, clears any court positions, and pulls it from
  /// Firestore so it disappears for joiners too.
  Future<void> cancelHostedGame(String gameId) async {
    hostedGames.removeWhere((g) => g.id == gameId);
    bookings.removeWhere((b) => b.gameId == gameId);
    requests.remove(gameId);
    courtPositions.remove(gameId);
    requests.refresh();
    courtPositions.refresh();
    _requestSubs.remove(gameId)?.cancel();
    _bookingSubs.remove(gameId)?.cancel();
    await GameSyncService.instance.deleteGame(gameId);
  }

  /// Replace a hosted game with an edited copy and republish it. Caller is
  /// responsible for only invoking this while no joiner has been confirmed
  /// yet — once a joiner is in, edits would change the deal under their
  /// feet. The detail-screen edit button enforces that gate.
  void updateHostedGame(Game updated) {
    final i = hostedGames.indexWhere((g) => g.id == updated.id);
    if (i < 0) return;
    // Keep the existing hostUid stamp through edits.
    final next = updated.hostUid != null
        ? updated
        : updated.copyWith(hostUid: hostedGames[i].hostUid);
    hostedGames[i] = next;
    GameSyncService.instance.updateGame(
        next.copyWith(hostSnapshot: currentUser.value));
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────
  String _nowTime() {
    final now = DateTime.now();
    final h = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final m = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $period';
  }

  List<Game> get myUpcomingGames {
    final booked = bookings
        .where((b) => b.status == 'confirmed')
        .map((b) {
          final g = hostedGames.firstWhereOrNull((g) => g.id == b.gameId) ??
              remoteGames.firstWhereOrNull((g) => g.id == b.gameId);
          return g != null ? (game: g, status: b.status) : null;
        })
        .whereType<({Game game, String status})>()
        .toList();

    final hosted = hostedGames
        .map((g) => (game: g, status: 'hosting'))
        .toList();

    return [
      ...booked.map((e) => e.game),
      ...hosted.map((e) => e.game),
    ];
  }
}
