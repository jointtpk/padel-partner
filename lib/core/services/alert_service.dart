import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../models/player_alert.dart';
import '../open_alert.dart';
import '../widgets/alert_banner.dart';
import 'safety_service.dart';

/// The signed-in player's alerts: join requests, friend requests, changes to
/// games and tournaments. Chat messages are not here; the inbox has those.
class AlertService {
  AlertService._();
  static final AlertService instance = AlertService._();

  final _all = <PlayerAlert>[].obs;
  String? _uid;
  StreamSubscription<List<PlayerAlert>>? _sub;
  Set<String>? _seen; // null until the first list has loaded

  /// Newest first.
  List<PlayerAlert> get alerts => _all
      .where((a) => !SafetyService.instance.isBlocked(a.fromUid))
      .toList();

  int get unread => alerts.where((a) => !a.read).length;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      FirebaseFirestore.instance.collection('users/$uid/alerts');

  /// Follows [uid]'s alerts. Safe to call again for the same account.
  void start(String uid) {
    if (_uid == uid) return;
    stop();
    _uid = uid;
    _sub = _collection(uid)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((s) =>
            [for (final d in s.docs) PlayerAlert.fromMap(d.id, d.data())])
        .listen(show, onError: (e) => debugPrint('AlertService error: $e'));
  }

  void stop() {
    _uid = null;
    _sub?.cancel();
    _sub = null;
    _seen = null;
    _all.clear();
  }

  /// Replaces the list, with a banner for one that has just arrived.
  @visibleForTesting
  void show(List<PlayerAlert> list) {
    final seen = _seen;
    _seen = {for (final a in list) a.id};
    _all.assignAll(list);
    if (seen == null) return;
    final fresh = alerts.firstWhereOrNull(
        (a) => !a.read && !seen.contains(a.id) && isRecent(a.createdAt));
    if (fresh == null) return;
    showAlertBanner(fresh.title, fresh.body, () {
      markRead([fresh.id]);
      openAlert(fresh);
    });
  }

  void markAllRead() =>
      markRead([for (final a in _all) if (!a.read) a.id]);

  Future<void> markRead(List<String> ids) async {
    final uid = _uid;
    if (uid == null || ids.isEmpty) return;
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final id in ids) {
        batch.update(_collection(uid).doc(id), {'read': true});
      }
      await batch.commit();
    } catch (e) {
      debugPrint('AlertService.markRead error: $e');
    }
  }
}
