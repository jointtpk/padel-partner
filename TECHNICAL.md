# Padel Partner — Technical Structure

This document describes how the codebase is organised and how data flows through the app. For setup instructions see [`SETUP.md`](SETUP.md). For outstanding work see [`TODO.md`](TODO.md).

---

## Folder layout

```
lib/
├── main.dart                       Entry — Firebase init, persisted user load,
│                                   identity bootstrap, GetX wiring
│
├── firebase_options.dart           FlutterFire-generated platform config
│
├── app/
│   ├── app_pages.dart               GetPage list — declarative route table
│   ├── routes.dart                  Route name constants
│   └── controllers/
│       └── app_controller.dart      Single source of truth: user, bookings,
│                                    friends, requests, chats, hosted games,
│                                    Firestore subscriptions, court positions
│
├── core/
│   ├── mock_data.dart               kMe, kRemotePlayers, playerById,
│   │                                Pakistan cities/areas
│   │
│   ├── models/
│   │   ├── player.dart              Profile (id, handle, level, tier, tags,
│   │   │                            isPro, …)
│   │   ├── game.dart                Hosted game (host, schedule, cost,
│   │   │                            playerIds, hostSnapshot, playerSnapshots)
│   │   ├── booking.dart             Booking + JoinRequest + ChatMessage
│   │   ├── friend.dart              FriendEntry + Subscription
│   │   └── game_time.dart           Time-of-day helpers (hasStarted, etc.)
│   │
│   ├── services/
│   │   ├── auth_service.dart        Thin Firebase Auth wrapper (anonymous)
│   │   ├── identity_service.dart    The signed-in player's UID
│   │   ├── user_storage.dart        SharedPreferences: active session +
│   │   │                            email-keyed registry
│   │   ├── state_storage.dart       Persists hostedGames + bookings
│   │   ├── game_sync_service.dart   ALL Firestore I/O lives here (games,
│   │   │                            requests, chat, friends)
│   │   ├── billing_service.dart     In-app purchase listener (Pro)
│   │   ├── deep_link_service.dart   padelpartner://join?d=… handler
│   │   ├── backend_service.dart     Calls the server in functions/
│   │   └── entitlement_service.dart Pro and trial status, decided by the server
│   │
│   ├── theme/
│   │   └── tokens.dart              AppColors, AppFonts, kBorderRadiusPill
│   │
│   └── widgets/
│       ├── avatar_widget.dart       Player avatar (photo, or initials if none)
│       ├── ball_widget.dart         Tennis-ball decoration
│       ├── chip_widget.dart         Variant pills + LevelBadge
│       ├── court_diagram.dart       2v2 court with slot avatars (1–4 slots)
│       ├── emoji_panel.dart         Emoji picker, in place of the keyboard in chats
│       ├── floating_nav.dart        Bottom nav (Home/Browse/Host/Chat/Me)
│       ├── game_card.dart           Open-court list card
│       ├── pp_button.dart           Primary button
│       ├── pp_logo.dart             Branding mark
│       ├── ad_banner.dart           Trial / upgrade banner
│       └── verified_tick.dart       Gold checkmark for Pro users
│
└── screens/
    ├── sign_up/                     4-step: info → OTP → profile → tags
    ├── sign_in/                     Email → code checked by the server → restore
    ├── home/                        Hero, upcoming, quick actions, feed
    ├── browse/                      All open courts (filters)
    ├── detail/                      Game detail + line-up + edit + chat CTA
    ├── host/                        4-step host wizard (court → time → vibe →
    │                                review)
    ├── requests/                    Approve / decline incoming requests
    ├── join/                        Confirmation after auto-approve
    ├── inbox/                       Threads list (game chats + DMs)
    ├── chat/                        Single thread (text + Firestore stream)
    ├── friends/                     Friends / Requests / Suggested tabs
    ├── profile/                     Stats / History / Partners + settings
    │                                menu (Friends, Requests, Sign out)
    ├── edit_profile/                Photo, name, handle, email, city, bio
    ├── subscription/                Pro paywall + IAP entry
    ├── tournaments/                 List, form, tournament (matches, table, bracket)
    │                                and the live score screen
    └── match_finished/              Post-game summary
```

---

## State management — GetX + reactive Rx

Everything global lives on `AppController` (`lib/app/controllers/app_controller.dart`). It's `Get.put`-ed permanently in `main.dart` and accessed everywhere as `AppController.to`.

### Reactive collections

| Field             | Type                              | Purpose                                             |
|-------------------|-----------------------------------|-----------------------------------------------------|
| `currentUser`     | `Rx<Player>`                       | Active user, mirrors `kMe`                          |
| `bookings`        | `RxList<Booking>`                  | My bookings — pending / confirmed / hosting         |
| `friends`         | `RxList<FriendEntry>`              | My friends + incoming/outgoing requests             |
| `requests`        | `RxMap<String, List<JoinRequest>>` | gameId → pending join requests (host's view)        |
| `gameChats`       | `RxMap<String, List<ChatMessage>>` | gameId → messages (synced via Firestore)            |
| `friendChats`     | `RxMap<String, List<ChatMessage>>` | friendUid → DM messages                             |
| `hostedGames`     | `RxList<Game>`                     | Games this user has hosted                          |
| `remoteGames`     | `RxList<Game>`                     | Live feed of all published games (Firestore stream) |
| `subscription`    | `Rx<Subscription>`                 | Trial / Pro plan state                              |
| `courtPositions`  | `RxMap<String, Map<String, int>>`  | Line-ups arranged on this phone, shown before they sync |

UI reads via `Obx(() => …)` which auto-rebuilds when any read Rx changes.

### Persistence layers

There are three layers, each with a distinct purpose:

1. **In-memory (Rx)** — lives only while the app is running.
2. **SharedPreferences** (`UserStorage`, `StateStorage`) — survives app kill, scoped to this install.
3. **Firestore** (`GameSyncService`) — survives anything, syncs across devices.

`AppController._hydrate()` rebuilds the in-memory state from SharedPreferences on launch, then Firestore listeners reconcile it with the cloud authority.

---

## Identity model — three layers

This is the trickiest part of the codebase, so it's worth understanding clearly:

| Layer                | Value                          | Used for                                                |
|----------------------|--------------------------------|---------------------------------------------------------|
| `kMe.id`             | Always the literal `'me'`      | Local comparisons inside the app (host slot, "is mine?")|
| `IdentityService.uid`| Stable cross-device UID        | Firestore writes (game ownership, request authorship)   |
| `Player.email`       | The user-typed email           | Sign-in / account lookup / registry key                 |

`kMe.id == 'me'` on every device — this is intentional. It keeps "is this me?" checks simple. The price is that any cross-device check must use the IdentityService UID instead of `kMe.id`.

### Where the UID comes from

The server (`functions/`) emails a 6-digit code, checks it, and only then issues a Firebase sign-in for the account that belongs to that email. `IdentityService.cached` is that sign-in's UID, or null when nobody is signed in. The database rules accept no other kind of sign-in, so `request.auth.uid` is the player's real identity.

The profile is saved in `users/{uid}`, so signing in on another phone restores it.

---

## Firestore schema

```
games/{gameId}                              Game.toMap() + hostUid + createdAt
   ├─ requests/{requesterUid}              JoinRequest with playerSnapshot
   └─ messages/{auto-id}                   Chat message {fromUid, text, t}

dms/{conversationId}                        conversationId = sorted(a,b).join('__')
   └─ messages/{auto-id}                   {fromUid, text, t}

users/{uid}                                 Full profile, readable only by its owner
   ├─ friends/{otherUid}                   {status, otherUid, otherSnapshot}
   │                                       status ∈ {pending_in, pending_out, friends}
   └─ usage/{yyyy-MM}                      Free-plan allowance used (server only)

tournaments/{id}                            Details, teams, standings, champion (server only)
   ├─ matches/{matchId}                    Teams, court, time, result, and `points`: who won
   │                                       each point, e.g. 'aabab'. The organiser's app
   │                                       writes points itself, so scoring is instant
   ├─ messages/{auto-id}                   {fromUid, text, t}. For the organiser and the
   │                                       tournament's playerUids
   └─ private/organiser                    Invite code, readable by the organiser

photos/{uid}                                {jpeg, updatedAt}. One small profile photo, readable by
                                            every signed-in player. See PhotoService
entitlements/{uid}                          Pro and trial dates (server only)
config/app                                  tournamentsNeedPro, set by the owner in the Firebase console
tournamentCodes, accounts, signInCodes, trials, purchases,
rateLimits                                  Server only, never readable by the app
```

### Snapshots-on-write pattern

Several documents embed a `Player` snapshot (e.g. `hostSnapshot` on a game, `playerSnapshot` on a join request, `otherSnapshot` on a friend entry). This is intentional:

- Players can't read each other's `users/{uid}` profile.
- Embedding the snapshot at write time lets every reader render the right name/avatar/level without a round-trip.
- The price is staleness: if you change your name, old games / requests still show your old name. Acceptable for MVP.
- Photos are not in the snapshots. `AvatarWidget` looks them up by UID, so a new or removed photo shows everywhere. A snapshot's own `id` is always `'me'`; give it the player's UID before showing it, or it gets the photo of whoever is looking.

### Player resolution flow

`playerById(uid)` (in `mock_data.dart`) resolves a UID to a `Player`:

```
if uid == kMe.id → return kMe              (always 'me')
if uid in kPlayers → return that            (currently empty)
return kRemotePlayers[uid]                  (populated by listeners)
```

`kRemotePlayers` is hydrated from three sources:

1. **Firestore request listener** — when a request comes in, `_onRemoteRequestsChanged` registers the requester's snapshot.
2. **Friends stream** — when a friend entry arrives, `syncFriends` registers the other party's snapshot.
3. **Hydrate on launch** — `Game.playerSnapshots` (persisted on each hosted game) is replayed into `kRemotePlayers`. This is what makes the host's line-up picker work after an app restart.

---

## Cross-device flows — end-to-end

### Hosting a game

```
[Host device]
  HostController.publish()
    → AppController.addHostedGame(game)
      → adds to hostedGames + bookings (status='hosting')
      → GameSyncService.publishGame(stamped)  # writes games/{id}
        → ever<List<Game>> persists to StateStorage

[Player device]
  GameSyncService.streamAllGames() emits
    → AppController.remoteGames updated
    → Home / Browse rebuild via Obx
```

### Player requests to join

```
[Player device]
  AppController.requestJoin(gameId)
    → bookings.add(Booking('pending'))
    → GameSyncService.requestJoin(gameId, joiner=currentUser.value)
      → games/{gameId}/requests/{playerUid}.set({playerSnapshot, …})

[Host device]
  GameSyncService.streamRequestsForGame(gameId) emits
    → AppController._onRemoteRequestsChanged
      → registerRemotePlayer(snapshot)  # so playerById(uid) resolves
      → requests[gameId] updated
    → Requests screen + Home badge rebuild
```

### Line-up on the court

`lineUpOf(game)` (`core/models/line_up.dart`) gives everyone in `playerIds` a place, so the host and approved players show on every phone without any extra data. When the host moves someone, `setCourtPosition` saves the arrangement to `games/{id}.positions` (player id → 0..3) in a write of its own. If the live database rules don't allow `positions` yet, only that write is refused, and other phones keep showing the joining order.

### Auto-approve

If the host turned it on, `requestToJoin` on the server adds the player to `playerIds`, `playerSnapshots` and `spots` itself and answers `{status: 'approved'}`. The host's phone picks them up in `syncHostedLineUps`. Because players can join without that phone, `updateGame` never sends who is in, and `approveRequest` adds one player instead of replacing the list.

The host can also invite a friend from an open place on the court. `inviteToGame` saves a request with status `invited` and the place (`slot`); the friend accepts with the same `requestToJoin`, which then lets them in at once and saves everyone's place, and `endInvite` declines it or takes it back.

### Host approves

```
[Host device]
  AppController.approveJoin(gameId, playerUid)
    → requests filtered, bookings flipped to 'confirmed'
    → game.copyWith(playerIds: [+uid], spots: -1, playerSnapshots: [+snapshot])
    → publishGame(updated)
    → updateRequestStatus(approved)

[Player device]
  GameSyncService.streamMyRequestStatus(gameId) emits 'approved'
    → AppController._onMyRequestStatusChanged
      → bookings[idx].status = 'confirmed'
      → toast: "You're in!"
```

### Chat (game thread)

```
[Either device]
  ChatScreen.initState()
    → AppController.ensureChatSubscribed(gameId)

  on send:
    AppController.sendGameMessage(gameId, text)
      → gameChats[gameId].add(local copy)        # immediate echo
      → GameSyncService.sendGameMessage(...)      # writes Firestore

  Firestore listener (running on every device with a confirmed booking):
    → streamGameMessages emits the full thread, sorted by createdAt
    → gameChats[gameId] = remote               # authoritative ordering
```

### Friend request

```
[Sender]
  AppController.addFriend(theirUid)
    → friends.add(FriendEntry(pending_out))
    → sendFriendRequest(myUid, theirUid)
      → batch write:
         users/{me}/friends/{them}      status=pending_out
         users/{them}/friends/{me}      status=pending_in, otherSnapshot=me

[Recipient]
  streamMyFriends(myUid) emits the new pending_in entry
    → syncFriends merges into local friends list
    → Friends screen "Requests" tab shows the request

  on accept:
    AppController.approveFriend(theirUid)
      → friends[idx].status = 'friends'
      → acceptFriendRequest:
         users/{me}/friends/{them}      status=friends (merge)
         users/{them}/friends/{me}      status=friends (merge)

  ever<friends> watcher kicks in:
    _ensureDmChatSub(theirUid) → subscribes to dms/{conversationId}/messages
```

---

## Routing

Every screen is registered in `lib/app/app_pages.dart` with a string constant from `lib/app/routes.dart`. Navigation:

```dart
Get.toNamed(Routes.detail, arguments: game);   // push
Get.offAllNamed(Routes.home);                   // replace stack
goBack();                                          // pop, see lib/core/navigation.dart
```

Arguments are read with `Get.arguments` inside the destination screen.

### Initial route

```dart
runApp(PadelPartnerApp(
  initialRoute: saved != null ? Routes.home : Routes.signUp,
));
```

A user with a saved profile lands on Home; first launch lands on Sign Up.

---

## Theming

All colours, fonts, and shape constants come from `lib/core/theme/tokens.dart`:

```dart
AppColors.blue900    // primary dark
AppColors.ball       // accent yellow-green
AppColors.ink        // body text
AppFonts.display(…)  // headers
AppFonts.body(…)     // body copy
AppFonts.mono(…)     // labels / metadata
kBorderRadiusPill    // 999
```

Component widgets (`PPChip`, `LevelBadge`, `AvatarWidget`, etc.) compose these tokens. Avoid using raw `Color(0x…)` or `TextStyle(…)` outside `tokens.dart`.

---

## Sign-out semantics

```dart
AppController.signOut()
  → UserStorage.clear()                 # removes active session
  → StateStorage.clearAll()             # hosted games + bookings
  → cancel games / friends / chat subscriptions
  → AuthService.signOut()               # Firebase sign-out
  → clear all Rx collections
  → reset currentUser to default placeholder
  → Get.offAllNamed(Routes.signUp)
```

The email-keyed registry in `UserStorage` is **not** cleared — it keeps profiles made before the server existed. Everyone else's comes back from the server.

---

## Graceful degradation

`GameSyncService` is the only place that talks to Firestore, and its reads and direct writes return a safe default (false / null / empty stream) on failure. Hosting, asking to join and opening a chat go through the server and throw `BackendException`, which `AppController` shows to the player.

---

## Conventions

- **Files**: snake_case (`court_diagram.dart`)
- **Classes**: PascalCase (`CourtDiagram`)
- **Private members**: `_camelCase`
- **Reactive types**: `Rx<T>`, `RxList<T>`, `RxMap<K,V>` (GetX)
- **Async**: `async/await`, never block the main isolate
- **Nullable everywhere external** comes in (`m['x'] as String?`); coerce at the boundary, then trust internally
- **Comments**: only when the WHY is non-obvious. Don't restate what the code says
