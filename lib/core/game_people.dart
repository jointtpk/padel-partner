import '../app/controllers/app_controller.dart';
import 'mock_data.dart';
import 'models/game.dart';
import 'models/player.dart';
import 'services/identity_service.dart';

/// The player behind [id] in [game]'s line-up. The host's id is `'me'` in
/// every game, so looking it up directly would show the viewer as the host.
Player? lineUpPlayer(Game game, String id) =>
    id == game.hostId && game.hostSnapshot != null
        // Its own id is 'me' in every game, which here would be this player.
        ? game.hostSnapshot!.copyWith(id: game.hostUid ?? '')
        : playerById(id) ?? game.playerSnapshots[id]?.copyWith(id: id);

/// Goes by the uid the server put on the game. Without one, only this phone's
/// own list knows. `hostId` is 'me' in every game, so it can't tell.
bool isHostOf(Game game, AppController store) => game.hostUid != null
    ? game.hostUid == IdentityService.instance.cached
    : store.hostedGames.any((g) => g.id == game.id);

/// Whether [id] in [game]'s line-up is the person holding the phone.
bool isMeIn(Game game, String id, AppController store) => id == game.hostId
    ? game.hostUid != null && game.hostUid == IdentityService.instance.cached ||
        store.hostedGames.any((g) => g.id == game.id)
    : id == IdentityService.instance.cached;

/// The player behind [id] in [game]'s line-up, as far as this phone knows.
/// Without a snapshot only the host's own phone knows who the host is.
Player? playerInGame(Game game, String id, AppController store) {
  if (id == IdentityService.instance.cached) return store.currentUser.value;
  if (id == game.hostId && game.hostSnapshot == null) {
    return store.hostedGames.any((g) => g.id == game.id)
        ? store.currentUser.value
        : null;
  }
  return lineUpPlayer(game, id);
}

/// Who stands where on the court, and which of the places is mine.
({Map<int, Player> players, int? mine}) courtOf(Game game, AppController store) {
  final players = <int, Player>{};
  int? mine;
  for (final (slot, id) in store.courtLineUp(game).indexed) {
    if (id == null) continue;
    final player = playerInGame(game, id, store);
    if (player == null) continue;
    players[slot] = player;
    if (isMeIn(game, id, store)) mine = slot;
  }
  return (players: players, mine: mine);
}
