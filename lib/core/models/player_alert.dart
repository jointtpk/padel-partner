import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

/// One line in the alerts list, written by the server (functions/src/alerts.js).
class PlayerAlert {
  const PlayerAlert({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.fromUid,
    this.gameId,
    this.tournamentId,
    this.read = false,
  });

  final String id;

  /// For example 'joinRequest'. The server can add kinds this version of the
  /// app doesn't know; those are shown but open nothing.
  final String kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? fromUid;
  final String? gameId;
  final String? tournamentId;
  final bool read;

  factory PlayerAlert.fromMap(String id, Map<String, dynamic> m) => PlayerAlert(
        id: id,
        kind: m['kind'] as String? ?? '',
        title: m['title'] as String? ?? '',
        body: m['body'] as String? ?? '',
        createdAt: (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        fromUid: m['fromUid'] as String?,
        gameId: m['gameId'] as String?,
        tournamentId: m['tournamentId'] as String?,
        read: m['read'] == true,
      );
}
