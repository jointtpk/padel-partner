import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/player.dart';

/// Persists the signed-in user's profile to SharedPreferences as JSON,
/// plus an email-keyed registry of all profiles known on this device.
///
/// The profile itself is also saved with the account on the server. The
/// registry keeps what only this device has, such as the profile photo, and
/// profiles made before the server existed.
class UserStorage {
  UserStorage._();

  static const _kUserKey     = 'current_user_v1';
  static const _kRegistryKey = 'user_registry_v1';

  // ── Current user ──────────────────────────────────────────────────────────

  static Future<void> save(Player p) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kUserKey, jsonEncode(p.toMap()));
    // Mirror into the registry so subsequent sign-ins can restore this
    // profile by email even after a sign-out wipes the active session.
    final email = p.email?.trim().toLowerCase();
    if (email != null && email.isNotEmpty) {
      final reg = await _loadRegistry();
      reg[email] = p;
      await _saveRegistry(reg);
    }
  }

  static Future<Player?> load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kUserKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return Player.fromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasUser() async => (await load()) != null;

  /// Clears the *active* session only — the registry of known emails is
  /// preserved so the user can sign back in with the same email and
  /// recover the same identity.
  static Future<void> clear() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kUserKey);
  }

  /// Permanently forgets [email] on this device: active session and registry
  /// entry. Used by account deletion.
  static Future<void> forget(String email) async {
    await clear();
    final reg = await _loadRegistry();
    reg.remove(email.trim().toLowerCase());
    await _saveRegistry(reg);
  }

  // ── Email registry ────────────────────────────────────────────────────────

  static Future<Player?> findByEmail(String email) async {
    final reg = await _loadRegistry();
    return reg[email.trim().toLowerCase()];
  }

  /// The profile to use for [email] after signing in: the one saved with the
  /// account, or else one from this device. Null if there is neither.
  static Future<Player?> merge(
      String email, Map<String, dynamic>? fromServer) async {
    final local = await findByEmail(email);
    if (fromServer == null) return local?.copyWith(email: email, isPro: false);
    try {
      return Player.fromMap(fromServer)
          .copyWith(email: email, photoPath: local?.photoPath);
    } catch (_) {
      return local?.copyWith(email: email, isPro: false);
    }
  }

  static Future<Map<String, Player>> _loadRegistry() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kRegistryKey);
    if (raw == null || raw.isEmpty) return <String, Player>{};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String, Player>{};
      m.forEach((k, v) {
        if (v is Map) {
          try {
            out[k] = Player.fromMap(Map<String, dynamic>.from(v));
          } catch (_) {/* skip malformed entries */}
        }
      });
      return out;
    } catch (_) {
      return <String, Player>{};
    }
  }

  static Future<void> _saveRegistry(Map<String, Player> reg) async {
    final sp = await SharedPreferences.getInstance();
    final m = <String, dynamic>{};
    reg.forEach((k, v) => m[k] = v.toMap());
    await sp.setString(_kRegistryKey, jsonEncode(m));
  }
}
