import 'player.dart';

class Game {
  const Game({
    required this.id,
    required this.club,
    required this.area,
    required this.when,
    required this.time,
    required this.duration,
    required this.level,
    required this.levelKey,
    required this.price,
    required this.spots,
    required this.total,
    required this.hostId,
    required this.playerIds,
    required this.vibe,
    required this.court,
    required this.weather,
    this.hot = false,
    this.totalCost,
    this.address,
    this.pinLat,
    this.pinLng,
    this.mapLink,
    this.autoApprove = false,
    this.hostUid,
    this.hostSnapshot,
    this.playerSnapshots = const {},
    this.positions = const {},
    this.startsAt,
  });

  final String id;
  final String club;
  final String area;
  final String when;
  final String time;
  final String duration;
  final String level;
  final String levelKey;
  final int price;
  final int spots;
  final int total;
  final String hostId;
  final List<String> playerIds;
  final String vibe;
  final String court;
  final String weather;
  final bool hot;
  final int? totalCost;
  final String? address;
  final double? pinLat;
  final double? pinLng;
  final String? mapLink;
  final bool autoApprove;
  /// Cross-device host identity (Firebase Auth UID or per-install UUID).
  /// Set when the game is published to Firestore. Used by the detail
  /// screen's "am I host?" check; the local-only `hostId` is `'me'` for
  /// every user and so can't disambiguate across devices.
  final String? hostUid;

  /// Snapshot of the host's player profile at publish time. Required for
  /// non-host devices to render the "Hosted by" card with the correct
  /// name / avatar / level — they have no way to look up the host's
  /// profile otherwise (`playerById(hostId)` would resolve 'me' to their
  /// own local kMe).
  final Player? hostSnapshot;

  /// uid → Player snapshot for every approved joiner. Stamped on the
  /// game when the host approves a request so the lineup survives an
  /// app restart (kRemotePlayers is in-memory only) and so other devices
  /// can render the line-up's names / avatars without a user lookup.
  final Map<String, Player> playerSnapshots;

  /// Player id → place on the court (0..3), as arranged by the host. Left out
  /// of [toMap] because it is saved on its own, by
  /// `GameSyncService.savePositions`.
  final Map<String, int> positions;

  /// Start time in milliseconds. The server counts the game as played once it
  /// is over. Null for games made by older app versions.
  final int? startsAt;

  Game copyWith({
    String? id, String? club, String? area, String? when, String? time,
    String? duration, String? level, String? levelKey, int? price,
    int? spots, int? total, String? hostId, List<String>? playerIds,
    String? vibe, String? court, String? weather, bool? hot,
    int? totalCost, String? address, double? pinLat, double? pinLng,
    String? mapLink, bool? autoApprove, String? hostUid, Player? hostSnapshot,
    Map<String, Player>? playerSnapshots, Map<String, int>? positions,
    int? startsAt,
  }) =>
      Game(
        id: id ?? this.id,
        club: club ?? this.club,
        area: area ?? this.area,
        when: when ?? this.when,
        time: time ?? this.time,
        duration: duration ?? this.duration,
        level: level ?? this.level,
        levelKey: levelKey ?? this.levelKey,
        price: price ?? this.price,
        spots: spots ?? this.spots,
        total: total ?? this.total,
        hostId: hostId ?? this.hostId,
        playerIds: playerIds ?? this.playerIds,
        vibe: vibe ?? this.vibe,
        court: court ?? this.court,
        weather: weather ?? this.weather,
        hot: hot ?? this.hot,
        totalCost: totalCost ?? this.totalCost,
        address: address ?? this.address,
        pinLat: pinLat ?? this.pinLat,
        pinLng: pinLng ?? this.pinLng,
        mapLink: mapLink ?? this.mapLink,
        autoApprove: autoApprove ?? this.autoApprove,
        hostUid: hostUid ?? this.hostUid,
        hostSnapshot: hostSnapshot ?? this.hostSnapshot,
        playerSnapshots: playerSnapshots ?? this.playerSnapshots,
        positions: positions ?? this.positions,
        startsAt: startsAt ?? this.startsAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id, 'club': club, 'area': area, 'when': when, 'time': time,
        'duration': duration, 'level': level, 'levelKey': levelKey,
        'price': price, 'spots': spots, 'total': total,
        'hostId': hostId, 'playerIds': playerIds, 'vibe': vibe,
        'court': court, 'weather': weather, 'hot': hot,
        'totalCost': totalCost, 'address': address,
        'pinLat': pinLat, 'pinLng': pinLng,
        'mapLink': mapLink, 'autoApprove': autoApprove,
        'hostUid': hostUid,
        'hostSnapshot': hostSnapshot?.toPublicMap(),
        'playerSnapshots':
            playerSnapshots.map((k, v) => MapEntry(k, v.toPublicMap())),
        if (startsAt != null) 'startsAt': startsAt,
      };

  factory Game.fromMap(Map<String, dynamic> m) => Game(
        id: m['id'] ?? '',
        club: m['club'] ?? '',
        area: m['area'] ?? '',
        when: m['when'] ?? '',
        time: m['time'] ?? '',
        duration: m['duration'] ?? '',
        level: m['level'] ?? '',
        levelKey: m['levelKey'] ?? 'regular',
        price: m['price'] ?? 0,
        spots: m['spots'] ?? 0,
        total: m['total'] ?? 4,
        hostId: m['hostId'] ?? '',
        playerIds: List<String>.from(m['playerIds'] ?? []),
        vibe: m['vibe'] ?? '',
        court: m['court'] ?? '',
        weather: m['weather'] ?? '',
        hot: m['hot'] ?? false,
        totalCost: m['totalCost'],
        address: m['address'],
        pinLat: (m['pinLat'] as num?)?.toDouble(),
        pinLng: (m['pinLng'] as num?)?.toDouble(),
        mapLink: m['mapLink'] as String?,
        autoApprove: m['autoApprove'] ?? false,
        hostUid: m['hostUid'] as String?,
        startsAt: (m['startsAt'] as num?)?.toInt(),
        positions: {
          if (m['positions'] is Map)
            for (final e in (m['positions'] as Map).entries)
              if (e.value is int) e.key.toString(): e.value as int,
        },
        hostSnapshot: m['hostSnapshot'] is Map
            ? Player.fromMap(Map<String, dynamic>.from(m['hostSnapshot'] as Map))
            : null,
        playerSnapshots: m['playerSnapshots'] is Map
            ? Map<String, Player>.fromEntries(
                (m['playerSnapshots'] as Map).entries.map((e) {
                  try {
                    return MapEntry(
                      e.key.toString(),
                      Player.fromMap(Map<String, dynamic>.from(e.value as Map)),
                    );
                  } catch (_) {
                    return null;
                  }
                }).whereType<MapEntry<String, Player>>(),
              )
            : const {},
      );
}
