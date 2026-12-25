import 'package:get/get.dart';

import '../app/controllers/app_controller.dart';
import '../app/routes.dart';
import '../screens/friends/friends_screen.dart';
import 'models/player_alert.dart';
import 'services/deep_link_service.dart';

/// Opens what [alert] is about. Does nothing if there is nothing left to open.
void openAlert(PlayerAlert alert) => _open(
      kind: alert.kind,
      title: alert.title,
      fromUid: alert.fromUid,
      gameId: alert.gameId,
      tournamentId: alert.tournamentId,
    );

/// Opens what a tapped push notification is about. The server sends [data]
/// (functions/src/alerts.js).
void openPush(Map<String, dynamic> data) => _open(
      kind: data['kind'] as String?,
      title: data['title'] as String? ?? '',
      fromUid: data['fromUid'] as String?,
      gameId: data['gameId'] as String?,
      tournamentId: data['tournamentId'] as String?,
      orElse: () => Get.toNamed(Routes.alerts),
    );

void openGameChat(String gameId, String title) => _openChat(
    gameId, {'gameId': gameId, 'title': title, 'type': 'game'});

void openFriendChat(String uid, String title) =>
    _openChat(uid, {'userId': uid, 'title': title, 'type': 'friend'});

void openTournamentChat(String id, String title) => _openChat(
    id, {'tournamentId': id, 'title': title, 'type': 'tournament'});

void _openChat(String id, Map<String, dynamic> arguments) {
  if (AppController.to.openChat == id) return;
  Get.toNamed(Routes.chat, arguments: arguments, preventDuplicates: false);
}

void _open({
  required String? kind,
  required String title,
  String? fromUid,
  String? gameId,
  String? tournamentId,
  void Function()? orElse,
}) {
  if (kind == 'gameMessage' && gameId != null) {
    openGameChat(gameId, title);
  } else if (kind == 'directMessage' && fromUid != null) {
    openFriendChat(fromUid, title);
  } else if (kind == 'tournamentMessage' && tournamentId != null) {
    openTournamentChat(tournamentId, title);
  } else if (kind == 'joinRequest') {
    Get.toNamed(Routes.requests);
  } else if (kind == 'friendRequest') {
    Get.toNamed(Routes.friends,
        arguments: FriendsScreen.requestsTab, preventDuplicates: false);
  } else if (kind == 'friendAccepted') {
    Get.toNamed(Routes.friends, preventDuplicates: false);
  } else if (tournamentId != null) {
    Get.toNamed(Routes.tournament,
        arguments: tournamentId, preventDuplicates: false);
  } else if (gameId != null) {
    DeepLinkService.instance.openGame(gameId);
  } else {
    orElse?.call();
  }
}
