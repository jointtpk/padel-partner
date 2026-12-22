import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'backend_service.dart';

/// Sign-in with a code sent by email.
///
/// The server creates, emails and checks the code. Only then does it issue a
/// Firebase sign-in for the account belonging to that email, so the uid is
/// the player's real identity and the database rules can rely on it.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  FirebaseAuth? get _auth {
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null; // Firebase isn't initialised
    }
  }

  /// The signed-in player's uid. Older versions of the app left anonymous
  /// sign-ins behind; those don't count.
  String? get uid {
    final user = _auth?.currentUser;
    return user == null || user.isAnonymous ? null : user.uid;
  }

  Future<void> requestCode(String email) =>
      BackendService.instance.call('requestSignInCode', {'email': email});

  /// Signs in with [code]. Returns the account's saved profile, or null if
  /// it doesn't have one yet. Throws [BackendException] if refused.
  Future<Map<String, dynamic>?> verifyCode(String email, String code) async {
    final res = await BackendService.instance
        .call('verifySignInCode', {'email': email, 'code': code});
    try {
      await _auth!.signInWithCustomToken(res['token'] as String);
    } catch (e) {
      debugPrint('AuthService.verifyCode error: $e');
      throw const BackendException("Couldn't sign you in. Please try again.");
    }
    return res['profile'] as Map<String, dynamic>?;
  }

  Future<void> signOut() async {
    try {
      await _auth?.signOut();
    } catch (e) {
      debugPrint('AuthService.signOut error: $e');
    }
  }
}
