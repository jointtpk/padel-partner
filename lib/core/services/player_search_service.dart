import 'package:flutter/foundation.dart';

import '../mock_data.dart';
import '../models/player.dart';
import 'backend_service.dart';

/// Finds players by name or username, through the server.
class PlayerSearchService {
  @visibleForTesting
  PlayerSearchService();
  static PlayerSearchService instance = PlayerSearchService();

  /// Throws [BackendException] with a message that can be shown.
  Future<List<Player>> search(String query) async {
    final data =
        await BackendService.instance.call('searchPlayers', {'query': query});
    final players = <Player>[];
    for (final p in (data['players'] as List? ?? const []).whereType<Map>()) {
      try {
        players.add(Player.fromMap({
          ...p,
          'id': p['uid'],
          // Not shown to people who only searched.
          'wins': 0, 'age': 0, 'gender': '',
        }));
      } catch (_) {/* skip an incomplete profile */}
    }
    // So that a request sent to one of them can show who it is for.
    for (final p in players) {
      kRemotePlayers.putIfAbsent(p.id, () => p);
    }
    return players;
  }
}
