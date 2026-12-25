import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'identity_service.dart';

/// Players' profile photos, in Firestore as `photos/{uid}`: one small JPEG
/// each. Kept apart from the profile copies on games, requests and friends, so
/// that a new photo shows everywhere at once and a deleted one is gone.
class PhotoService {
  @visibleForTesting
  PhotoService();

  /// Replaced in tests.
  static PhotoService instance = PhotoService();

  static const _maxAge = Duration(minutes: 10);

  final _entries = <String, _Entry>{};

  /// True once the server has said that I have no photo.
  final iHaveNone = false.obs;

  String? get myUid => IdentityService.instance.cached;

  /// The photo of [uid], or null while it loads and if there is none.
  /// Follows changes when read inside an `Obx`.
  Uint8List? photoOf(String uid) {
    final entry = _entries.putIfAbsent(uid, _Entry.new);
    final asked = entry.askedAt;
    if (asked == null || DateTime.now().difference(asked) > _maxAge) {
      entry.askedAt = DateTime.now();
      _load(uid, entry);
    }
    return entry.jpeg.value;
  }

  /// Looks again for photos that are already here, the next time they show.
  void refresh() {
    for (final entry in _entries.values) {
      entry.askedAt = null;
    }
  }

  Future<void> _load(String uid, _Entry entry) async {
    final version = entry.version;
    try {
      await for (final (:jpeg, :fromServer) in read(uid)) {
        // Signed out, or I changed my photo in the meantime.
        if (_entries[uid] != entry || entry.version != version) return;
        if (!listEquals(entry.jpeg.value, jpeg)) entry.jpeg.value = jpeg;
        if (fromServer && uid == myUid) iHaveNone.value = jpeg == null;
      }
    } catch (e) {
      debugPrint('PhotoService: no photo for $uid: $e');
    }
  }

  /// Makes [jpeg] my photo, or removes it if null. Returns whether that worked.
  Future<bool> saveMine(Uint8List? jpeg) async {
    final uid = myUid;
    if (uid == null) return false;
    try {
      await write(uid, jpeg);
    } catch (e) {
      debugPrint('PhotoService.saveMine error: $e');
      return false;
    }
    final entry = _entries.putIfAbsent(uid, _Entry.new);
    entry
      ..version += 1
      ..askedAt = DateTime.now()
      ..jpeg.value = jpeg;
    iHaveNone.value = jpeg == null;
    return true;
  }

  /// Forgets everything, when signing out.
  void clear() {
    _entries.clear();
    iHaveNone.value = false;
  }

  /// The bytes of a stored photo. On iPhone they arrive as a plain list instead
  /// of a [Blob], because Flutter converts them before the Firestore plugin can.
  @visibleForTesting
  static Uint8List? bytesFrom(Object? stored) => switch (stored) {
        Blob(:final bytes) => bytes,
        List() => Uint8List.fromList(stored.cast<int>()),
        _ => null,
      };

  /// What this phone remembers, if anything, then what the server has.
  @protected
  Stream<({Uint8List? jpeg, bool fromServer})> read(String uid) async* {
    final ref = FirebaseFirestore.instance.doc('photos/$uid');
    for (final source in [Source.cache, Source.server]) {
      try {
        final doc = await ref.get(GetOptions(source: source));
        yield (
          jpeg: bytesFrom(doc.data()?['jpeg']),
          fromServer: source == Source.server,
        );
      } on FirebaseException {
        if (source == Source.server) rethrow;
      }
    }
  }

  @protected
  Future<void> write(String uid, Uint8List? jpeg) {
    final ref = FirebaseFirestore.instance.doc('photos/$uid');
    return (jpeg == null
            ? ref.delete()
            : ref.set({
                'jpeg': Blob(jpeg),
                'updatedAt': FieldValue.serverTimestamp(),
              }))
        .timeout(const Duration(seconds: 30));
  }
}

class _Entry {
  final jpeg = Rx<Uint8List?>(null);
  DateTime? askedAt;

  /// Goes up when I change my photo, so that an older answer is ignored.
  int version = 0;
}
