import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/booking.dart' show ChatMessage;
import '../models/tournament.dart';
import 'backend_service.dart';
import 'identity_service.dart';
import 'safety_service.dart';

/// Tournaments in Firestore. The server (functions/src/tournaments.js) decides
/// everything except scoring, which the organiser's phone writes itself so
/// that it is instant and survives a weak connection.
class TournamentService {
  TournamentService();

  /// Replaced in tests.
  static TournamentService instance = TournamentService();

  CollectionReference<Map<String, dynamic>> get _all =>
      FirebaseFirestore.instance.collection('tournaments');

  String? get myUid => IdentityService.instance.cached;

  static List<Tournament> _read(QuerySnapshot<Map<String, dynamic>> s) {
    final out = <Tournament>[];
    for (final d in s.docs) {
      try {
        final t = Tournament.fromMap(d.id, d.data());
        if (!SafetyService.instance.isBlocked(t.organiserUid)) out.add(t);
      } catch (e) {
        debugPrint('TournamentService: skipped ${d.id}: $e');
      }
    }
    return out;
  }

  /// Ones I organise, entered or was invited to, newest first.
  Stream<List<Tournament>> watchMine() => _all
      .where('memberUids', arrayContains: myUid)
      .limit(100)
      .snapshots()
      .map((s) => _read(s)
        ..sort((a, b) => b.details.startsOn.compareTo(a.details.startsOn)));

  /// Ones anybody may enter, newest first.
  Stream<List<Tournament>> watchOpen() => _all
      .where('registration', isEqualTo: 'open')
      .orderBy('startsOn', descending: true)
      .limit(50)
      .snapshots()
      .map(_read);

  /// Whether creating one needs Pro. The owner sets this on the server, so it
  /// can change without an app update. Until then anyone can create.
  Stream<bool> watchNeedsPro() => FirebaseFirestore.instance
      .doc('config/app')
      .snapshots()
      .map((s) => s.data()?['tournamentsNeedPro'] == true);

  /// Null if it no longer exists.
  Stream<Tournament?> watch(String id) => _all.doc(id).snapshots().map(
      (s) => s.exists ? Tournament.fromMap(s.id, s.data()!) : null);

  Stream<List<TournamentMatch>> watchMatches(String id) => _all
      .doc(id)
      .collection('matches')
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              TournamentMatch.fromMap(d.data(),
                  isPending: d.metadata.hasPendingWrites),
          ]);

  /// The code that lets a player into an invite-only tournament. Only the
  /// organiser can read it.
  Future<String> inviteCode(String id) async =>
      (await _all.doc(id).collection('private').doc('organiser').get())
          .data()!['code'] as String;

  /// Hard to guess, because whoever has the id can watch.
  static String newId() {
    const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return 't_${List.generate(20, (_) => letters[random.nextInt(letters.length)]).join()}';
  }

  /// Runs [action] on the server. Throws [BackendException] if refused.
  Future<Map<String, dynamic>> run(String action, String id,
          [Map<String, dynamic> data = const {}]) =>
      BackendService.instance
          .call('tournament', {'action': action, 'id': id, ...data});

  /// Counts as invited from now on. Returns the tournament's id.
  Future<String> useCode(String code) async =>
      (await BackendService.instance
          .call('tournament', {'action': 'useCode', 'code': code}))['id'] as String;

  /// The newest messages in the chat, oldest first.
  Stream<List<ChatMessage>> watchMessages(String id) => _all
      .doc(id)
      .collection('messages')
      .orderBy('createdAt')
      .limitToLast(200)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              ChatMessage(
                from: d['fromUid'] == myUid ? 'me' : d['fromUid'] as String,
                text: d['text'] as String,
                t: d['t'] as String,
                sentAt:
                    (d['createdAt'] as Timestamp?)?.microsecondsSinceEpoch ?? 0,
              ),
          ]);

  /// Shows in [watchMessages] at once, even offline; the future ends when the
  /// server has it.
  Future<void> sendMessage(String id, ChatMessage message) =>
      _all.doc(id).collection('messages').add({
        'fromUid': myUid,
        'text': message.text,
        't': message.t,
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// Saves the points so far, or a new court and time. Takes effect on this
  /// phone at once, even offline; the future ends when the server has it.
  Future<void> updateMatch(String id, String matchId,
          {String? points, bool? live, int? court, DateTime? startsAt}) =>
      _all.doc(id).collection('matches').doc(matchId).update({
        if (points != null) 'points': points,
        if (live != null) 'live': live,
        if (court != null) 'court': court,
        if (startsAt != null) 'startsAt': Timestamp.fromDate(startsAt),
      });
}
