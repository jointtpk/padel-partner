import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Users this device has blocked, keyed by their cross-device sync uid.
///
/// The set is reactive, so any `Obx` that reads [isBlocked] rebuilds as soon
/// as someone is blocked or unblocked.
class SafetyService {
  SafetyService._();
  static final SafetyService instance = SafetyService._();

  static const _kBlockedKey = 'blocked_uids_v1';

  final blocked = <String>{}.obs;

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    blocked.assignAll(sp.getStringList(_kBlockedKey) ?? const []);
  }

  bool isBlocked(String? uid) => blocked.contains(uid);

  Future<void> block(String uid) async {
    blocked.add(uid);
    await _save();
  }

  Future<void> unblock(String uid) async {
    blocked.remove(uid);
    await _save();
  }

  Future<void> clear() async {
    blocked.clear();
    await _save();
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(_kBlockedKey, blocked.toList());
  }
}
